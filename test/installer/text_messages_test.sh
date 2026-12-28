#!/usr/bin/env bash
# Tests install.sh's text message settings (for Events), without a network or Docker: the
# installer's functions are loaded without running it.
#
#   test/installer/text_messages_test.sh
#
# Checks: the step is skipped while Events are off; an unattended install keeps complete
# settings for each provider and refuses incomplete ones; "Off" clears them; another
# provider doesn't keep the last one's keys; the secret is masked in the review; the
# settings reach .env; and --reconfigure offers texts only while Events are on.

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

expect "skipped while Events are off" "$(
    EVENTS_ENABLED=false SMS_PROVIDER=telnyx
    configure_texts
    echo "$SMS_PROVIDER"
)" "telnyx"

expect "keeps complete Telnyx settings" "$(
    EVENTS_ENABLED=true SMS_PROVIDER=telnyx SMS_FROM=+15550001111 SMS_API_SECRET=key SMS_ACCOUNT_ID=stale
    configure_texts >/dev/null
    echo "$SMS_PROVIDER $SMS_FROM $SMS_API_SECRET ${SMS_ACCOUNT_ID:-none} $SMS_COUNTRY_CODES"
)" "telnyx +15550001111 key none 1"

expect "keeps complete Twilio settings" "$(
    EVENTS_ENABLED=true SMS_PROVIDER=twilio SMS_FROM=MG123 SMS_ACCOUNT_ID=AC1 SMS_API_KEY=SK1 SMS_API_SECRET=s SMS_COUNTRY_CODES=1,44
    configure_texts >/dev/null
    echo "$SMS_PROVIDER $SMS_FROM $SMS_ACCOUNT_ID $SMS_API_KEY $SMS_COUNTRY_CODES"
)" "twilio MG123 AC1 SK1 1,44"

out="$( (EVENTS_ENABLED=true SMS_PROVIDER=twilio SMS_FROM=+15550001111 SMS_API_SECRET=s; configure_texts) 2>&1 || true)"
case "$out" in
    *"need these settings too: account ID, API key SID"*) pass "refuses incomplete Twilio settings" ;;
    *) fail "refuses incomplete Twilio settings" "$out" ;;
esac

expect "Off clears the settings" "$(
    EVENTS_ENABLED=true SMS_PROVIDER=none SMS_FROM=+15550001111 SMS_API_SECRET=key
    configure_texts >/dev/null
    echo "[${SMS_PROVIDER}${SMS_FROM}${SMS_API_SECRET}]"
)" "[]"

expect "the secret is a secret" "$(is_secret SMS_API_SECRET && echo yes)" "yes"

expect "the settings reach .env" "$(
    SMS_PROVIDER=plivo SMS_FROM=+15550001111 SMS_ACCOUNT_ID=MA1 SMS_API_SECRET=token SMS_COUNTRY_CODES=1
    write_env_file "$WORK/env" >/dev/null
    grep -E '^SMS_(PROVIDER|ACCOUNT_ID|API_SECRET)=' "$WORK/env" | tr '\n' ' '
)" "SMS_PROVIDER='plivo' SMS_ACCOUNT_ID='MA1' SMS_API_SECRET='token' "

# --reconfigure's menu, answered "2) Address" then "no": the menu itself is what's tested.
# shellcheck disable=SC2329  # the configure_address stub is called by specify_settings
menu() { printf '2\nn\n' | (INTERACTIVE=true EVENTS_ENABLED="$1"; configure_address() { :; }; specify_settings) 2>&1 | grep -c "Text messages for Events" || true; }
expect "reconfigure offers texts while Events are on" "$(menu true)" "1"
expect "and not while they're off" "$(menu false)" "0"

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
