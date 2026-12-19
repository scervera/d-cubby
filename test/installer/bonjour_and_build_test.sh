#!/usr/bin/env bash
# Tests two install.sh details, without Docker or launchd: the installer's functions are
# loaded without running it.
#
#   test/installer/bonjour_and_build_test.sh
#
# Checks: each install has its own Bonjour LaunchAgent (a second install on the same Mac,
# with COMPOSE_PROJECT_NAME, never replaces the first one's announcement); BONJOUR accepts
# on/off and true/false, yes/no, 1/0, and refuses anything else; a failed image build says so
# and why, instead of "stopped unexpectedly".

# The installer's functions read the settings set here, which ShellCheck can't see. The
# commands passed to in_installer are in single quotes on purpose: they expand in the
# installer's shell, not this one.
# shellcheck disable=SC2034,SC2016

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }

# Everything before the first mode handler is definitions and option parsing.
# shellcheck disable=SC2016  # the $ is the regex's, not the shell's
sed -n '1,/^if \[ "\$MODE" = ca-cert \]; then$/p' "$REPO/install.sh" | sed '$d' > "$WORK/functions.sh"

# in_installer [VAR=value...] -- COMMANDS: runs COMMANDS in a fresh shell with the
# installer's functions loaded, after setting the variables. Prints stdout and stderr.
in_installer() {
    local assignments=()
    while [ "$1" != "--" ]; do assignments+=("$1"); shift; done
    shift
    env ${assignments[@]+"${assignments[@]}"} bash -c '
        commands="$1"
        set --
        source "$0" >/dev/null 2>&1
        set +e +o pipefail
        trap - ERR
        eval "$commands"' "$WORK/functions.sh" "$*" 2>&1
}

# --- One LaunchAgent per install ----------------------------------------------------------
expect_label() {  # expect_label PROJECT EXPECTED
    local got
    if [ -z "$1" ]; then
        got="$(in_installer -u COMPOSE_PROJECT_NAME -- 'printf %s "$BONJOUR_AGENT_LABEL"')"
    else
        got="$(in_installer COMPOSE_PROJECT_NAME="$1" -- 'printf %s "$BONJOUR_AGENT_LABEL"')"
    fi
    if [ "$got" = "$2" ]; then pass "LaunchAgent for project '${1:-(default)}' is $2"
    else fail "LaunchAgent for project '${1:-(default)}'" "expected $2, got $got"; fi
}
expect_label "" org.dcubby.bonjour
expect_label d-cubby org.dcubby.bonjour
expect_label dcubby-upgtest org.dcubby.bonjour.dcubby-upgtest
expect_label my_test org.dcubby.bonjour.my-test

# --- BONJOUR values -----------------------------------------------------------------------
expect_bonjour() {  # expect_bonjour VALUE EXPECTED
    local got
    got="$(in_installer BONJOUR="$1" -- 'normalize_bonjour; printf %s "$BONJOUR"')"
    if [ "$got" = "$2" ]; then pass "BONJOUR='$1' means '$2'"
    else fail "BONJOUR='$1'" "expected '$2', got '$got'"; fi
}
expect_bonjour on on
expect_bonjour ON on
expect_bonjour true on
expect_bonjour yes on
expect_bonjour 1 on
expect_bonjour off off
expect_bonjour false off
expect_bonjour no off
expect_bonjour 0 off
expect_bonjour "" ""

out="$(in_installer BONJOUR=maybe -- 'normalize_bonjour; echo "went on"' || true)"
if [[ "$out" == *"BONJOUR must be on or off (it is 'maybe')"* ]] && [[ "$out" != *"went on"* ]]; then
    pass "BONJOUR='maybe' stops the installer"
else
    fail "BONJOUR='maybe' stops the installer" "$out"
fi

# --- A failed image build ------------------------------------------------------------------
out="$(in_installer -- '
    write_env_file() { :; }
    dc() { echo "docker: failed to solve: 401 Unauthorized" >&2; return 1; }
    BUILD=true PENDING_FILE=/dev/null
    prepare_images
    echo "went on"' || true)"
if [[ "$out" == *"couldn't build the images"* ]] && [[ "$out" == *"docker logout"* ]] &&
    [[ "$out" != *"stopped unexpectedly"* ]] && [[ "$out" != *"went on"* ]]; then
    pass "a failed build says so, and how to fix it"
else
    fail "a failed build says so, and how to fix it" "$out"
fi

echo ""
if [ "$failures" -eq 0 ]; then echo "All Bonjour and build checks passed."; else echo "$failures check(s) failed."; exit 1; fi
