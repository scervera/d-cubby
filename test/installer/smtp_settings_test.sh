#!/usr/bin/env bash
# Tests install.sh's email (SMTP) step, without a network or Docker: the installer's
# functions are loaded without running it.
#
#   test/installer/smtp_settings_test.sh
#
# Checks: a login with its password is kept; a login without one is refused when unattended
# and asked again when interactive; no login means no password.

# The installer's functions read the settings set here, which ShellCheck can't see:
# shellcheck disable=SC2034,SC2030,SC2031  # each test sets its settings in its own subshell

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }
expect() {  # expect NAME GOT WANTED
    if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3
got:      $2"; fi
}

cd "$WORK"
# Everything before the first mode handler is definitions and option parsing.
# shellcheck disable=SC2016  # the $ is the regex's, not the shell's
sed -n '1,/^if \[ "\$MODE" = ca-cert \]; then$/p' "$REPO/install.sh" | sed '$d' > functions.sh
set --
# shellcheck disable=SC1091
source ./functions.sh >/dev/null
INTERACTIVE=false
RUN_TESTS=false

expect "keeps a login and its SMTP key" "$(
    SMTP_HOST=smtp-relay.brevo.com SMTP_FROM=dam@example.org SMTP_USERNAME=abc@smtp-brevo.com SMTP_PASSWORD=xsmtpsib-key
    configure_smtp >/dev/null
    echo "$SMTP_USERNAME $SMTP_PASSWORD"
)" "abc@smtp-brevo.com xsmtpsib-key"

out="$( (SMTP_HOST=smtp-relay.brevo.com SMTP_FROM=dam@example.org SMTP_USERNAME=abc@smtp-brevo.com SMTP_PASSWORD=""; configure_smtp) 2>&1 || true)"
case "$out" in
    *"SMTP_PASSWORD is needed too"*) pass "refuses a login without a password when unattended" ;;
    *) fail "refuses a login without a password when unattended" "$out" ;;
esac

# Interactive: the first time the password is left empty, the step starts again.
printf 'y\nsmtp-relay.brevo.com\n587\n1\nabc@smtp-brevo.com\n\ny\n\n\n\n\nxsmtpsib-key\ndam@example.org\n' > answers
expect "asks again when the password is left empty" "$(
    INTERACTIVE=true SMTP_HOST="" SMTP_USERNAME="" SMTP_PASSWORD="" SMTP_FROM=""
    configure_smtp < answers > out.txt 2>&1
    grep -c "A login needs its password" out.txt
    echo "$SMTP_USERNAME $SMTP_PASSWORD $SMTP_FROM"
)" "1
abc@smtp-brevo.com xsmtpsib-key dam@example.org"

expect "no login, no password" "$(
    SMTP_HOST=relay.local SMTP_FROM=dam@example.org SMTP_USERNAME="" SMTP_PASSWORD=stale
    configure_smtp >/dev/null
    echo "[$SMTP_PASSWORD]"
)" "[]"

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
