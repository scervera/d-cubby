#!/usr/bin/env bash
# Tests install.sh's public beta notice without Docker: a stub `docker` that fails makes the
# installer stop at its preflight check, right after the notice and any question.
#
#   test/installer/beta_notice_test.sh
#
# Checks: unattended installs (--non-interactive, or piped) show the notice and never ask;
# an interactive first install asks, and stops cleanly on "no"; upgrades get the short notice.

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/docker"
chmod +x "$WORK/bin/docker"

# fresh_dir NAME: an install folder with this checkout's installer and no .env.
fresh_dir() {
    local dir="$WORK/$1"
    mkdir -p "$dir/docker"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$dir/"
    cp "$REPO/docker/Caddyfile" "$dir/docker/"
    echo "$dir"
}

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }

# run_installer DIR STDIN ARGS...: runs install.sh with the stub docker; prints its output,
# with the exit status on the last line.
run_installer() {
    local dir="$1" input="$2"; shift 2
    local status=0 out
    out="$(cd "$dir" && printf '%s' "$input" | PATH="$WORK/bin:$PATH" APP_HOST=localhost bash ./install.sh "$@" 2>&1)" || status=$?
    printf '%s\nexit=%s\n' "$out" "$status"
}

# run_in_tty DIR ANSWER ARGS...: the same, with a terminal on stdin (an interactive install).
# The answer is typed after a pause, as a person would: input sent at once can reach the
# terminal before the installer reads it.
run_in_tty() {
    local dir="$1" input="$2"; shift 2
    local cmd="cd '$dir' && PATH='$WORK/bin':\"\$PATH\" bash ./install.sh $*; echo exit=\$?"
    if script --version >/dev/null 2>&1; then  # util-linux
        { sleep 2; printf '%s' "$input"; sleep 2; } | script -qec "$cmd" /dev/null 2>&1
    else                                       # BSD / macOS
        { sleep 2; printf '%s' "$input"; sleep 2; } | script -q /dev/null bash -c "$cmd" 2>&1
    fi | tr -d '\r'
}

NOTICE="Public Beta · Not for production use"
QUESTION="Continue installing the D-cubby beta?"

# 1. --non-interactive: the notice, no question, on to the preflight check.
dir="$(fresh_dir noninteractive)"
out="$(run_installer "$dir" "" --non-interactive </dev/null)"
if [[ "$out" == *"$NOTICE"* && "$out" == *"verify that you can restore from a backup"* && "$out" != *"$QUESTION"* && "$out" == *"Checking this server"* ]]; then
    pass "--non-interactive shows the notice and doesn't ask"
else fail "--non-interactive shows the notice and doesn't ask" "$out"; fi

# 2. Piped (no terminal, no flag): treated as unattended, so it doesn't ask either.
dir="$(fresh_dir piped)"
out="$(run_installer "$dir" "n
")"
if [[ "$out" == *"$NOTICE"* && "$out" != *"$QUESTION"* && "$out" != *"Nothing was installed"* && "$out" == *"Checking this server"* ]]; then
    pass "a piped install shows the notice and doesn't ask"
else fail "a piped install shows the notice and doesn't ask" "$out"; fi

# 3. Interactive, answering no: stops before changing anything.
dir="$(fresh_dir interactive-no)"
out="$(run_in_tty "$dir" "n
")"
if [[ "$out" == *"$NOTICE"* && "$out" == *"$QUESTION"* && "$out" == *"Nothing was installed"* && "$out" == *"exit=0"* && "$out" != *"Checking this server"* && ! -e "$dir/.env" ]]; then
    pass "an interactive install asks, and 'no' stops it with nothing written"
else fail "an interactive install asks, and 'no' stops it with nothing written" "$out"; fi

# 4. Interactive, answering yes: goes on to install.
dir="$(fresh_dir interactive-yes)"
out="$(run_in_tty "$dir" "y
")"
if [[ "$out" == *"$QUESTION"* && "$out" == *"Checking this server"* ]]; then
    pass "an interactive install goes on after 'yes'"
else fail "an interactive install goes on after 'yes'" "$out"; fi

# 5. Upgrade: the short notice, no question.
dir="$(fresh_dir upgrade)"
printf "APP_VERSION='0.1.0'\nAPP_URL='http://localhost'\n" > "$dir/.env"
out="$(run_installer "$dir" "" --upgrade </dev/null)"
if [[ "$out" == *"D-cubby is a public beta: not for production use."* && "$out" == *"restore"* && "$out" != *"$QUESTION"* ]]; then
    pass "--upgrade shows the short notice and doesn't ask"
else fail "--upgrade shows the short notice and doesn't ask" "$out"; fi

# 6. Reconfiguring an install: no notice (it's not new and not an upgrade).
dir="$(fresh_dir reconfigure)"
printf "APP_VERSION='0.1.0'\nAPP_URL='http://localhost'\n" > "$dir/.env"
out="$(run_installer "$dir" "" --reconfigure --non-interactive </dev/null)"
if [[ "$out" != *"$NOTICE"* && "$out" != *"$QUESTION"* ]]; then
    pass "--reconfigure doesn't repeat the notice"
else fail "--reconfigure doesn't repeat the notice" "$out"; fi

if [ "$failures" -ne 0 ]; then echo "$failures failed."; exit 1; fi
echo "All installer beta-notice tests passed."
