#!/usr/bin/env bash
# Installs the dcubby command, which installs and upgrades a D-cubby server:
#
#   curl -fsSL https://github.com/scervera/d-cubby/releases/latest/download/get-dcubby.sh | bash
#
# Then: dcubby install
#
# As root it installs to /usr/local (bin/dcubby, lib/d-cubby/); otherwise to ~/.local.
# Settings, through the environment:
#   DCUBBY_VERSION=0.3.0    a specific release instead of the newest
#   DCUBBY_PREFIX=/opt/x    install to /opt/x/bin and /opt/x/lib/d-cubby
# On a Mac, Homebrew works too: brew install scervera/tap/dcubby
#
# Requires: bash, curl, tar.

set -Eeo pipefail

REPO_URL="${D_CUBBY_RELEASES_URL:-https://github.com/scervera/d-cubby/releases}"

die() { echo "✗ $*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "curl is required."
command -v tar >/dev/null 2>&1 || die "tar is required."

if [ -n "${DCUBBY_PREFIX:-}" ]; then prefix="$DCUBBY_PREFIX"
elif [ "$(id -u)" = 0 ]; then prefix=/usr/local
else prefix="$HOME/.local"; fi

version="${DCUBBY_VERSION:-}"
version="${version#v}"
if [ -z "$version" ]; then
    url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$REPO_URL/latest")" || die "Couldn't reach $REPO_URL."
    version="${url##*/tag/v}"
    case "$version" in [0-9]*) ;; *) die "Couldn't find the newest D-cubby release." ;; esac
fi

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

"$tmp/$name/dcubby" self-install "$prefix/lib/d-cubby" "$prefix/bin"
echo ""
echo "Next: dcubby install"
echo "Already running D-cubby from a release folder? Run dcubby upgrade in that folder."
