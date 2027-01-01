#!/usr/bin/env bash
# Tests that install.sh catches a Licensed Edition install without a release version (an
# installer from a checkout or branch download) at the edition question, before the license key
# and everything after it. No Docker needed: a stub `docker` passes the installer's first checks.
#
#   test/installer/licensed_version_test.sh

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

mkdir -p "$WORK/bin"
cat > "$WORK/bin/docker" <<'STUB'
#!/bin/sh
case "$1" in info|version) exit 0 ;; compose) [ "$2" = version ]; exit ;; esac
exit 1
STUB
chmod +x "$WORK/bin/docker"
export COMPOSE_PROJECT_NAME=d-cubby-installer-test

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }

fresh_dir() {
    local dir="$WORK/$1"
    mkdir -p "$dir/docker"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$dir/"
    cp "$REPO/docker/Caddyfile" "$dir/docker/"
    echo "$dir"
}

# run_in_tty DIR ANSWERS ARGS...: in a terminal, each answer typed after a pause.
# Ends with Ctrl-C, for an installer that is still asking questions.
run_in_tty() {
    local dir="$1" answers="$2" a; shift 2
    local cmd="cd '$dir' && PATH='$WORK/bin':\"\$PATH\" bash ./install.sh $*; echo exit=\$?"
    type_answers() { for a in $answers; do sleep 2; printf '%s\n' "$a"; done; sleep 3; printf '\003'; sleep 1; }
    { if script --version >/dev/null 2>&1; then type_answers | script -qec "$cmd" /dev/null 2>&1
    else type_answers | script -q /dev/null bash -c "$cmd" 2>&1; fi || true; } | tr -d '\r'
}

run_unattended() {
    local dir="$1" status=0; shift
    (cd "$dir" && PATH="$WORK/bin:$PATH" APP_HOST=localhost OPTIONAL_GEMS=sync DAM_SYNC_LICENSE=DCUBBY1.a.b \
        bash ./install.sh --non-interactive --no-start --skip-tests "$@" 2>&1 </dev/null) || status=$?
    echo "exit=$status"
}

HELP="The Licensed Edition needs a release version"

dir="$(fresh_dir tty-latest)"; out="$(run_in_tty "$dir" "y 2")"
if [[ "$out" == *"Which edition"* && "$out" == *"$HELP"* && "$out" != *"License key"* && "$out" != *"── Address"* && "$out" == *"exit=1"* && ! -e "$dir/.env" ]]; then
    pass "choosing Licensed without a version stops before the license key"
else fail "choosing Licensed without a version stops before the license key" "$out"; fi

dir="$(fresh_dir tty-version)"; out="$(run_in_tty "$dir" "y 2" --version 0.10.0)"
if [[ "$out" == *"License key"* && "$out" != *"$HELP"* ]]; then
    pass "with --version it goes on to the license key"
else fail "with --version it goes on to the license key" "$out"; fi

dir="$(fresh_dir tty-bundle)"; echo 0.10.0 > "$dir/VERSION"; out="$(run_in_tty "$dir" "y 2")"
if [[ "$out" == *"License key"* && "$out" != *"$HELP"* ]]; then
    pass "a release bundle goes on to the license key"
else fail "a release bundle goes on to the license key" "$out"; fi

dir="$(fresh_dir tty-community)"; out="$(run_in_tty "$dir" "y 1")"
if [[ "$out" == *"── Address"* && "$out" != *"$HELP"* ]]; then
    pass "the Community Edition needs no version"
else fail "the Community Edition needs no version" "$out"; fi

dir="$(fresh_dir unattended)"; out="$(run_unattended "$dir")"
if [[ "$out" == *"$HELP"* && "$out" != *"── Address"* && "$out" == *"exit=1"* && ! -e "$dir/.env" ]]; then
    pass "an unattended install stops too, with nothing written"
else fail "an unattended install stops too, with nothing written" "$out"; fi

dir="$(fresh_dir unattended-build)"; out="$(run_unattended "$dir" --build)"
if [[ "$out" != *"$HELP"* && "$out" == *"── Address"* ]]; then
    pass "--build needs no version"
else fail "--build needs no version" "$out"; fi

if [ "$failures" -ne 0 ]; then echo "$failures failed."; exit 1; fi
echo "All Licensed Edition version tests passed."
