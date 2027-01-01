#!/usr/bin/env bash
# Tests install.sh's Events and text message settings, without a network or Docker: the
# installer's functions are loaded without running it.
#
#   test/installer/text_messages_test.sh
#
# Checks: the step is skipped while Events are off; an unattended install keeps complete
# settings for each provider (Brevo too) and refuses incomplete ones; "Off" clears them; another
# provider doesn't keep the last one's keys; the secret is masked in the review; the
# settings reach .env. Events: turning them off and on, their numbers' defaults and checks,
# the warning when guests can't get a code, and the Events line in --reconfigure's menu.
# Brevo's texts are offered when email goes through Brevo, only when someone is answering.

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

expect "keeps complete Brevo settings" "$(
    EVENTS_ENABLED=true SMS_PROVIDER=brevo SMS_FROM=+18005550100 SMS_API_SECRET=xkeysib SMS_ACCOUNT_ID=stale SMS_API_KEY=stale
    configure_texts >/dev/null
    echo "$SMS_PROVIDER $SMS_FROM $SMS_API_SECRET [${SMS_ACCOUNT_ID}${SMS_API_KEY}]"
)" "brevo +18005550100 xkeysib []"

out="$( (EVENTS_ENABLED=true SMS_PROVIDER=brevo SMS_FROM=Acme SMS_API_SECRET=""; configure_texts) 2>&1 || true)"
case "$out" in
    *"need these settings too: secret"*) pass "refuses Brevo without its API key" ;;
    *) fail "refuses Brevo without its API key" "$out" ;;
esac

expect "doesn't offer Brevo's texts when unattended" "$(
    EVENTS_ENABLED=true SMTP_HOST=smtp-relay.brevo.com SMS_PROVIDER=""
    configure_texts >/dev/null
    echo "[$SMS_PROVIDER]"
)" "[]"

# Interactive, with email through Brevo: yes to Brevo's texts, then the sender, the key and
# the countries. The provider menu isn't shown.
printf 'y\n+18005550100\nxkeysib\n\n' > answers
expect "offers Brevo's texts when email goes through Brevo" "$(
    INTERACTIVE=true EVENTS_ENABLED=true SMTP_HOST=smtp-relay.brevo.com SMS_PROVIDER="" SMS_FROM="" SMS_API_SECRET=""
    configure_texts < answers > out.txt 2>&1
    grep -c "Text provider" out.txt || true
    echo "$SMS_PROVIDER $SMS_FROM $SMS_API_SECRET $SMS_COUNTRY_CODES"
)" "0
brevo +18005550100 xkeysib 1"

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

expect "Events stay off, and ask nothing more" "$(
    EVENTS_ENABLED=false EVENT_CONTACT_RETENTION_DAYS=""
    configure_events >/dev/null
    echo "$EVENTS_ENABLED [${EVENT_CONTACT_RETENTION_DAYS}]"
)" "false []"

expect "Events on take the defaults" "$(
    EVENTS_ENABLED=true SMTP_HOST=smtp.example.org SMS_PROVIDER=""
    configure_events >/dev/null
    echo "$EVENTS_ENABLED $EVENT_CONTACT_RETENTION_DAYS $EVENT_MIN_FREE_GB $EVENT_CODES_PER_DAY"
)" "true 30 10 1000"

expect "and keep what was set" "$(
    EVENTS_ENABLED=true SMTP_HOST=smtp.example.org SMS_PROVIDER="" EVENT_CONTACT_RETENTION_DAYS=7 EVENT_MIN_FREE_GB=50 EVENT_CODES_PER_DAY=200
    configure_events >/dev/null
    echo "$EVENT_CONTACT_RETENTION_DAYS $EVENT_MIN_FREE_GB $EVENT_CODES_PER_DAY"
)" "7 50 200"

out="$( (EVENTS_ENABLED=true SMTP_HOST=smtp.example.org EVENT_CONTACT_RETENTION_DAYS=thirty; configure_events) 2>&1 || true)"
case "$out" in
    *"EVENT_CONTACT_RETENTION_DAYS must be a whole number"*) pass "refuses days that aren't a number" ;;
    *) fail "refuses days that aren't a number" "$out" ;;
esac

out="$( (EVENTS_ENABLED=true SMTP_HOST="" SMS_PROVIDER=""; configure_events) 2>&1)"
case "$out" in
    *"Guests can't get a code yet"*) pass "warns when guests can't get a code" ;;
    *) fail "warns when guests can't get a code" "$out" ;;
esac

expect "the Events settings reach .env" "$(
    EVENTS_ENABLED=true EVENT_CONTACT_RETENTION_DAYS=14 EVENT_MIN_FREE_GB=10 EVENT_CODES_PER_DAY=1000
    write_env_file "$WORK/env" >/dev/null
    grep -E '^EVENT' "$WORK/env" | tr '\n' ' '
)" "EVENTS_ENABLED='true' EVENT_CONTACT_RETENTION_DAYS='14' EVENT_MIN_FREE_GB='10' EVENT_CODES_PER_DAY='1000' "

# --reconfigure's menu, answered "2) Address" then "no": the menu itself is what's tested.
# shellcheck disable=SC2329  # the configure_address stub is called by specify_settings
menu() { printf '2\nn\n' | (INTERACTIVE=true EVENTS_ENABLED="$1" SMS_PROVIDER="$2"; configure_address() { :; }; specify_settings) 2>&1 | grep -o "Events — [a-z, ]*" || true; }
expect "reconfigure shows Events while on" "$(menu true telnyx)" "Events — on, text messages telnyx"
expect "and while off" "$(menu false "")" "Events — off"

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
