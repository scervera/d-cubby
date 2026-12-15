#!/usr/bin/env bash
# Tests how get-dcubby.sh and dcubby upgrade pick a version, pre-releases included, against
# a local stand-in for GitHub's releases (fake_releases.py) holding assets built by
# packaging/make-release-assets.sh, so nothing is published. A stub docker stops the server
# upgrade itself: these tests are about which dcubby (and so which D-cubby) gets installed.
#
#   test/installer/release_channels_test.sh        (needs python3, curl)

# check() evaluates its condition when it runs, so the conditions are in single quotes.
# shellcheck disable=SC2016

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
server_pid=""
cleanup() { [ -z "$server_pid" ] || kill "$server_pid" 2>/dev/null || true; rm -rf "$WORK"; }
trap cleanup EXIT
failures=0

STABLE=0.10.0
VERSIONS="0.9.0 $STABLE 0.11.0-beta.2 0.11.0-beta.10"

for v in $VERSIONS; do
    "$REPO/packaging/make-release-assets.sh" "$v" "$WORK/releases/download/v$v" >/dev/null
done

python3 "$REPO/test/installer/fake_releases.py" "$WORK/releases" "$STABLE" "$WORK/port" &
server_pid=$!
disown "$server_pid" 2>/dev/null || true
for _ in $(seq 50); do [ -s "$WORK/port" ] && break; sleep 0.1; done
[ -s "$WORK/port" ] || { echo "The fake release server didn't start."; exit 1; }
BASE="http://127.0.0.1:$(cat "$WORK/port")"
export D_CUBBY_RELEASES_URL="$BASE/releases" D_CUBBY_RELEASES_API="$BASE/api/releases"

mkdir -p "$WORK/stub"
printf '#!/bin/sh\nexit 1\n' > "$WORK/stub/docker"
printf '#!/bin/sh\necho "brew $*" >> "%s/brew.log"\nexit 1\n' "$WORK" > "$WORK/stub/brew"
chmod +x "$WORK/stub/docker" "$WORK/stub/brew"
export PATH="$WORK/stub:$PATH"

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }
check() {  # check NAME CONDITION OUTPUT
    if eval "$2"; then pass "$1"; else fail "$1" "$3"; fi
}

# get NAME URL [VAR=value...]: curl URL | bash, as the README says, into its own prefix
# and config folder. Prints the output.
get() {
    local name="$1" url="$2"; shift 2
    mkdir -p "$WORK/$name"
    curl -fsSL "$url" | env "$@" DCUBBY_PREFIX="$WORK/$name/prefix" XDG_CONFIG_HOME="$WORK/$name/config" bash 2>&1
}
installed() { "$WORK/$1/prefix/bin/dcubby" version --short; }
channel_file() { cat "$WORK/$1/config/d-cubby/channel" 2>/dev/null || echo none; }

# an install folder for dcubby upgrade, at VERSION.
make_home() {
    local name="$1" version="$2" home="$WORK/$1/home"
    mkdir -p "$home"
    tar xzf "$WORK/releases/download/v$version/d-cubby-$version.tar.gz" -C "$WORK/$name"
    cp -R "$WORK/$name/d-cubby-$version/." "$home/"
    printf "APP_VERSION='%s'\nAPP_URL='http://localhost'\n" "$version" > "$home/.env"
    echo "$home"
}
upgrade() {  # upgrade NAME ARGS...
    local name="$1"; shift
    XDG_CONFIG_HOME="$WORK/$name/config" "$WORK/$name/prefix/bin/dcubby" upgrade --home "$WORK/$name/home" "$@" 2>&1 || true
}

echo "Fresh installs"
out="$(get latest "$BASE/releases/latest/download/get-dcubby.sh")"
check "the latest get-dcubby.sh installs the newest release, not a pre-release" '[ "$(installed latest)" = "$STABLE" ] && [ "$(channel_file latest)" = none ]' "$out"
check "get-dcubby.sh shows the public beta notice" '[[ "$out" == *"public beta: not for production use"* ]]' "$out"

out="$(get beta2 "$BASE/releases/download/v0.11.0-beta.2/get-dcubby.sh")"
check "a pre-release's own get-dcubby.sh installs exactly that pre-release" '[ "$(installed beta2)" = 0.11.0-beta.2 ] && [ "$(channel_file beta2)" = beta ]' "$out"

out="$(get channel "$BASE/releases/latest/download/get-dcubby.sh" DCUBBY_CHANNEL=beta)"
check "DCUBBY_CHANNEL=beta installs the newest pre-release (beta.10 is newer than beta.2)" '[ "$(installed channel)" = 0.11.0-beta.10 ] && [ "$(channel_file channel)" = beta ]' "$out"

out="$(get pinned "$BASE/releases/latest/download/get-dcubby.sh" DCUBBY_VERSION=0.11.0-beta.2)"
check "DCUBBY_VERSION picks a pre-release from any get-dcubby.sh" '[ "$(installed pinned)" = 0.11.0-beta.2 ]' "$out"

out="$(get older "$BASE/releases/download/v0.9.0/get-dcubby.sh" DCUBBY_CHANNEL=stable)"
check "DCUBBY_CHANNEL=stable installs the newest release" '[ "$(installed older)" = "$STABLE" ]' "$out"

echo "Upgrades"
make_home beta2 0.11.0-beta.2 >/dev/null
out="$(upgrade beta2)"
check "a beta upgrades to the newest pre-release, never back to the release" \
    '[ "$(installed beta2)" = 0.11.0-beta.10 ] && [[ "$out" != *"Going back"* ]]' "$out"

make_home latest "$STABLE" >/dev/null
out="$(upgrade latest)"
check "a release on the stable channel isn't offered pre-releases" \
    '[ "$(installed latest)" = "$STABLE" ] && [[ "$out" == *"up to date ($STABLE)"* ]]' "$out"

out="$(upgrade latest --channel beta)"
check "dcubby upgrade --channel beta moves a release to the newest pre-release, and remembers it" \
    '[ "$(installed latest)" = 0.11.0-beta.10 ] && [ "$(channel_file latest)" = beta ]' "$out"

make_home pinned 0.11.0-beta.2 >/dev/null
out="$(upgrade pinned --version 0.11.0-beta.2)"
check "dcubby upgrade --version stays on the version asked for" '[ "$(installed pinned)" = 0.11.0-beta.2 ]' "$out"

out="$(upgrade pinned --channel nightly)"
check "an unknown channel is refused" '[[ "$out" == *"Unknown channel"* ]] && [ "$(installed pinned)" = 0.11.0-beta.2 ]' "$out"

# dcubby installed by Homebrew (its path is in a Cellar): Homebrew has no pre-releases.
mkdir -p "$WORK/brew/Cellar/dcubby/$STABLE" && tar xzf "$WORK/releases/download/v$STABLE/d-cubby-$STABLE.tar.gz" -C "$WORK/brew"
cp -R "$WORK/brew/d-cubby-$STABLE/." "$WORK/brew/Cellar/dcubby/$STABLE/"
make_home brew "$STABLE" >/dev/null
out="$(XDG_CONFIG_HOME="$WORK/brew/config" "$WORK/brew/Cellar/dcubby/$STABLE/dcubby" upgrade --home "$WORK/brew/home" --channel beta 2>&1 || true)"
check "Homebrew installs are told how to get a pre-release, and brew isn't run" \
    '[[ "$out" == *"Homebrew has only releases"* && "$out" == *"/download/v0.11.0-beta.10/get-dcubby.sh"* ]] && [ ! -e "$WORK/brew.log" ]' "$out"

if [ "$failures" -ne 0 ]; then echo "$failures failed."; exit 1; fi
echo "All release channel tests passed."
