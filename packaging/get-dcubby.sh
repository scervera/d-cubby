#!/usr/bin/env bash
# Installs the dcubby command, which installs and upgrades a D-cubby server:
#
#   curl -fsSL https://github.com/scervera/d-cubby/releases/latest/download/get-dcubby.sh | bash
#
# Then: dcubby install
#
# The copy attached to each release installs that release, pre-releases included, so this
# installs exactly VERSION (a beta, for example):
#   curl -fsSL https://github.com/scervera/d-cubby/releases/download/vVERSION/get-dcubby.sh | bash
#
# As root it installs to /usr/local (bin/dcubby, lib/d-cubby/); otherwise to ~/.local.
# Settings, through the environment:
#   DCUBBY_VERSION=0.3.0    a specific release instead of the newest
#   DCUBBY_CHANNEL=beta     the newest version, pre-releases included (stable: releases
#                           only). dcubby upgrade remembers it.
#   DCUBBY_PREFIX=/opt/x    install to /opt/x/bin and /opt/x/lib/d-cubby
# On a Mac, Homebrew works too: brew install scervera/tap/dcubby
#
# Requires: bash, curl, tar.

set -Eeo pipefail

REPO_URL="${D_CUBBY_RELEASES_URL:-https://github.com/scervera/d-cubby/releases}"
RELEASES_API="${D_CUBBY_RELEASES_API:-https://api.github.com/repos/scervera/d-cubby/releases?per_page=50}"
# The release workflow sets this in the copy attached to each release (see
# packaging/make-release-assets.sh); here, unset means the newest release.
RELEASE_VERSION=""

die() { echo "✗ $*" >&2; exit 1; }

# version_gt A B: A is newer than B in semver order. The same as version_gt in dcubby.
version_gt() {
    [ "$1" = "$2" ] && return 1
    local a="${1%%-*}" b="${2%%-*}" i x y n
    local IFS=.
    # shellcheck disable=SC2206
    local pa=($a) pb=($b)
    for i in 0 1 2; do
        x="${pa[$i]:-0}"; y="${pb[$i]:-0}"
        [ "$x" -gt "$y" ] 2>/dev/null && return 0
        [ "$x" -lt "$y" ] 2>/dev/null && return 1
    done
    [ "$1" = "$a" ] && [ "$2" = "$b" ] && return 1
    [ "$1" = "$a" ] && return 0
    [ "$2" = "$b" ] && return 1
    # shellcheck disable=SC2206
    local qa=(${1#*-}) qb=(${2#*-})
    n=${#qa[@]}; [ ${#qb[@]} -gt "$n" ] && n=${#qb[@]}
    for ((i = 0; i < n; i++)); do
        x="${qa[$i]:-}"; y="${qb[$i]:-}"
        [ -z "$x" ] && return 1
        [ -z "$y" ] && return 0
        [ "$x" = "$y" ] && continue
        case "$x$y" in
            *[!0-9]*)
                case "$x" in *[!0-9]*) ;; *) return 1 ;; esac
                case "$y" in *[!0-9]*) ;; *) return 0 ;; esac
                [ "$x" \> "$y" ] && return 0; return 1 ;;
            *) [ "$x" -gt "$y" ] && return 0; return 1 ;;
        esac
    done
    return 1
}

command -v curl >/dev/null 2>&1 || die "curl is required."
command -v tar >/dev/null 2>&1 || die "tar is required."

if [ -n "${DCUBBY_PREFIX:-}" ]; then prefix="$DCUBBY_PREFIX"
elif [ "$(id -u)" = 0 ]; then prefix=/usr/local
else prefix="$HOME/.local"; fi

channel="${DCUBBY_CHANNEL:-}"
case "$channel" in ""|stable|beta) ;; *) die "Unknown DCUBBY_CHANNEL '$channel': use stable or beta." ;; esac

# Which version: DCUBBY_VERSION, else the newest on DCUBBY_CHANNEL, else the release this
# copy came with, else the newest release.
version="${DCUBBY_VERSION:-}"
version="${version#v}"
if [ -z "$version" ] && [ "$channel" = beta ]; then
    body="$(curl -fsSL -H 'Accept: application/vnd.github+json' "$RELEASES_API")" \
        || die "Couldn't list the releases at $RELEASES_API (GitHub's rate limit? Try again later, or set DCUBBY_VERSION)."
    for v in $(printf '%s\n' "$body" | grep -o '"tag_name": *"v[^"]*"' | sed 's/.*"v//; s/"$//'); do
        printf '%s' "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$' || continue
        if [ -z "$version" ] || version_gt "$v" "$version"; then version="$v"; fi
    done
    [ -n "$version" ] || die "Couldn't find any D-cubby release."
fi
[ -n "$version" ] || [ "$channel" = stable ] || version="$RELEASE_VERSION"
if [ -z "$version" ]; then
    url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$REPO_URL/latest")" || die "Couldn't reach $REPO_URL."
    version="${url##*/tag/v}"
    case "$version" in [0-9]*) ;; *) die "Couldn't find the newest D-cubby release." ;; esac
fi
# A pre-release puts dcubby on the beta channel, so upgrades don't go back to a release.
if [ -z "$channel" ]; then case "$version" in *-*) channel=beta ;; esac; fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
name="d-cubby-$version"
echo "Downloading D-cubby $version…"
curl -fsSL --retry 3 -o "$tmp/$name.tar.gz" "$REPO_URL/download/v$version/$name.tar.gz" \
    || die "Couldn't download D-cubby $version."
curl -fsSL --retry 3 -o "$tmp/$name.tar.gz.sha256" "$REPO_URL/download/v$version/$name.tar.gz.sha256" \
    || die "Couldn't download the checksum for D-cubby $version."
expected="$(cut -d' ' -f1 < "$tmp/$name.tar.gz.sha256")"
if command -v sha256sum >/dev/null 2>&1; then actual="$(sha256sum "$tmp/$name.tar.gz" | cut -d' ' -f1)"
else actual="$(shasum -a 256 "$tmp/$name.tar.gz" | cut -d' ' -f1)"; fi
[ "$actual" = "$expected" ] || die "The download doesn't match its checksum."
tar xzf "$tmp/$name.tar.gz" -C "$tmp"
[ -x "$tmp/$name/dcubby" ] || die "D-cubby $version is older than the dcubby command; install 0.3.0 or later."

DCUBBY_CHANNEL="$channel" "$tmp/$name/dcubby" self-install "$prefix/lib/d-cubby" "$prefix/bin"
echo ""
echo "D-cubby is a public beta: not for production use. Keep the originals of your files"
echo "outside D-cubby, and check that you can restore from a backup before upgrading."
echo ""
echo "Next: dcubby install"
if [ "$(uname -s)" = Linux ] && ! command -v docker >/dev/null 2>&1; then
    echo "Docker isn't installed yet: dcubby install offers to install it (or add --install-docker"
    echo "to install it without being asked)."
fi
echo "Already running D-cubby from a release folder? Run dcubby upgrade in that folder."
