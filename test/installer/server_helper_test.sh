#!/usr/bin/env bash
# Tests the server helper: dcubby helper run --once against requests written as the API
# writes them (a fake dcubby command records what it was asked to run), what it refuses,
# and install.sh's side (--helper options, the Compose override). No Docker needed.
#
#   test/installer/server_helper_test.sh

# The functions under test read the settings set here; the stubs are called by them:
# shellcheck disable=SC2034,SC2016,SC2329

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3
got:      $2"; fi; }

mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/docker"
chmod +x "$WORK/bin/docker"

# The fake dcubby the helper runs: records its arguments and the settings it was given, and
# prints JSON for status. FAKE_EXIT: its exit status.
cat > "$WORK/bin/fake-dcubby" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$FAKE_RECORD.args"
env | grep -E '^(BACKUP_|STORAGE_|S3_|RESTORE_PASSPHRASE|DCUBBY_HELPER_JOB)' | sort > "$FAKE_RECORD.env" || true
[ "$1" = status ] && echo '{"version":"0.13.5"}'
echo "fake dcubby ran" >&2
exit "${FAKE_EXIT:-0}"
FAKE
chmod +x "$WORK/bin/fake-dcubby"

HOME_DIR="$WORK/home"
mkdir -p "$HOME_DIR/helper/requests" "$HOME_DIR/helper/jobs"
printf 'name: d-cubby\n' > "$HOME_DIR/docker-compose.yml"
printf "APP_URL='http://localhost'\nSERVER_HELPER='on'\nBACKUP_HOST_PATH=''\n" > "$HOME_DIR/.env"
export FAKE_RECORD="$WORK/record"

echo 0 > "$WORK/counter"
# request COMMAND [KEY=VALUE...]: writes a request as the API does; prints its id.
request() {
    local id line key value
    local n; n=$(( $(cat "$WORK/counter") + 1 )); echo "$n" > "$WORK/counter"
    id="$(printf '%024x' "$n")"
    {
        printf 'COMMAND=%s\n' "$(printf '%s' "$1" | base64 | tr -d '\n')"
        printf 'BY=%s\n' "$(printf '%s' owner@example.org | base64 | tr -d '\n')"
        shift
        for line in "$@"; do
            key="${line%%=*}"; value="${line#*=}"
            printf '%s=%s\n' "$key" "$(printf '%s' "$value" | base64 | tr -d '\n')"
        done
    } > "$HOME_DIR/helper/requests/$id.req"
    echo "$id"
}
run_once() {
    rm -f "$FAKE_RECORD.args" "$FAKE_RECORD.env"
    DCUBBY_HELPER_COMMAND="$WORK/bin/fake-dcubby" bash "$REPO/dcubby" --home "$HOME_DIR" helper run --once 2>&1
}
job_value() { sed -n "s/^$2=//p" "$HOME_DIR/helper/jobs/$1/status"; }
args() { cat "$FAKE_RECORD.args" 2>/dev/null || echo "(not run)"; }

# --- What it runs -----------------------------------------------------------------------
id="$(request backup_list P_OFFSITE=true)"
run_once >/dev/null
check "backup_list runs backup list --json --offsite" "$(args)" "backup list --json --offsite"
check "a finished job says so, with the exit status" "$(job_value "$id" STATE) $(job_value "$id" EXIT) $(job_value "$id" COMMAND)" "done 0 backup_list"
check "the request is gone once it is read" "$(find "$HOME_DIR/helper/requests" -name '*.req' | wc -l | tr -d ' ')" 0
if [ -n "$(sed -n 's/^AT=//p' "$HOME_DIR/helper/heartbeat")" ]; then pass "the helper writes its heartbeat"; else fail "the helper writes its heartbeat" "$(cat "$HOME_DIR/helper/heartbeat" 2>&1)"; fi

id="$(request status)"
BACKUP_PASSPHRASE=from-the-helpers-own-env run_once >/dev/null
check "JSON goes to output, not the log" "$(cat "$HOME_DIR/helper/jobs/$id/output")" '{"version":"0.13.5"}'
if grep -q "fake dcubby ran" "$HOME_DIR/helper/jobs/$id/log" && grep -q "owner@example.org asked for: dcubby status --json" "$HOME_DIR/helper/jobs/$id/log"; then
    pass "the log says who asked for what, and what the command printed on stderr"
else fail "the log says who asked for what, and what the command printed on stderr" "$(cat "$HOME_DIR/helper/jobs/$id/log")"; fi
check "the command gets no settings from the helper's own environment" "$(grep -v DCUBBY_HELPER_JOB "$FAKE_RECORD.env")" ""
check "the command knows it runs as a helper job" "$(cat "$FAKE_RECORD.env")" "DCUBBY_HELPER_JOB=$id"

id="$(request restore P_BACKUP_ID=20261231-120000 P_WITH_SETTINGS=true P_MIGRATE_STORAGE=false S_RESTORE_PASSPHRASE='a secret phrase')"
FAKE_EXIT=3 run_once >/dev/null
check "restore runs unattended, with only the options asked for" "$(args)" "restore 20261231-120000 --with-settings --non-interactive --yes"
check "the passphrase goes in the environment" "$(grep RESTORE "$FAKE_RECORD.env")" "RESTORE_PASSPHRASE=a secret phrase"
check "the exit status is kept" "$(job_value "$id" EXIT)" 3
if grep -rq "a secret phrase" "$HOME_DIR/helper"; then fail "no secret is left in the helper folder" "$(grep -rl "a secret phrase" "$HOME_DIR/helper")"
else pass "no secret is left in the helper folder"; fi

mkdir -p "$WORK/from/snapshots"
request backup_show P_FROM="$WORK/from/" >/dev/null
run_once >/dev/null
check "backup_show from another backup folder" "$(args)" "backup show --json --from $WORK/from"

request backup_setup P_FOLDER="$WORK/new-backups" S_BACKUP_PASSPHRASE=twelve-chars-or-more >/dev/null
run_once >/dev/null
check "backup_setup into a new folder" "$(args) | $(grep -E '^BACKUP_(HOST_PATH|PASSPHRASE)' "$FAKE_RECORD.env" | tr '\n' ' ')" \
    "backup setup --non-interactive | BACKUP_HOST_PATH=$WORK/new-backups BACKUP_PASSPHRASE=twelve-chars-or-more "

request storage_set P_PROVIDER=s3 P_ENDPOINT=https://acct.r2.cloudflarestorage.com P_BUCKET=media P_ACCESS_KEY_ID=AK S_SECRET_ACCESS_KEY=sk >/dev/null
run_once >/dev/null
check "storage_set to a bucket" "$(args) | $(grep -E '^S3_(BUCKET|SECRET_ACCESS_KEY)|^STORAGE_PROVIDER' "$FAKE_RECORD.env" | tr '\n' ' ')" \
    "storage set --non-interactive --yes | S3_BUCKET=media S3_SECRET_ACCESS_KEY=sk STORAGE_PROVIDER=s3 "

# --- What it refuses --------------------------------------------------------------------
refused() {  # refused NAME EXPECTED_LOG_TEXT COMMAND [KEY=VALUE...]
    local name="$1" text="$2" id; shift 2
    id="$(request "$@")"
    run_once >/dev/null
    if [ ! -f "$FAKE_RECORD.args" ] && [ "$(job_value "$id" EXIT)" = 1 ] && grep -qF "$text" "$HOME_DIR/helper/jobs/$id/log"; then pass "refuses $name"
    else fail "refuses $name" "ran: $(args); log: $(cat "$HOME_DIR/helper/jobs/$id/log" 2>&1)"; fi
}
refused "a command not on its list" "Unknown command" "rm_rf"
refused "a value a command doesn't take" "status doesn't take FROM" status P_FROM=/tmp
refused "a backup folder in a system folder" "system folder" backup_setup P_FOLDER=/etc/d-cubby S_BACKUP_PASSPHRASE=twelve-chars-or-more
refused "the home folder as a backup folder" "choose a folder of its own" backup_setup P_FOLDER="$HOME" S_BACKUP_PASSPHRASE=twelve-chars-or-more
mkdir -p "$WORK/full"; touch "$WORK/full/somebody-elses-file"
refused "a backup folder that holds other files" "already holds other files" backup_setup P_FOLDER="$WORK/full" S_BACKUP_PASSPHRASE=twelve-chars-or-more
refused "a path with .." "no . or .." backup_setup P_FOLDER="$WORK/new/../../etc" S_BACKUP_PASSPHRASE=twelve-chars-or-more
refused "a relative path" "starting with /" backup_setup P_FOLDER=backups S_BACKUP_PASSPHRASE=twelve-chars-or-more
refused "--from a folder that holds no backups" "isn't a D-cubby backup folder" restore P_FROM="$WORK/full"
refused "a made-up backup id" "That isn't a backup" restore P_BACKUP_ID="--with-settings"
refused "an option smuggled into a value" "characters that aren't allowed" offsite_setup P_BUCKET="b --yes"
refused "a URL with a quote" "characters that aren't allowed" storage_set P_PROVIDER=s3 P_BUCKET=b P_ENDPOINT="https://x'y"
refused "a true/false that is neither" "must be true or false" restore P_WITH_SETTINGS=yes
refused "a secret with a line break" "line breaks" backup_show S_RESTORE_PASSPHRASE="$(printf 'a\nb')"

printf 'COMMAND=%s\n' "$(printf status | base64)" > "$HOME_DIR/helper/requests/not-an-id.req"
run_once >/dev/null
if [ ! -e "$HOME_DIR/helper/requests/not-an-id.req" ] && [ ! -e "$HOME_DIR/helper/jobs/not-an-id" ] && [ ! -f "$FAKE_RECORD.args" ]; then
    pass "a request with a bad name is dropped"
else fail "a request with a bad name is dropped" "$(ls "$HOME_DIR/helper/requests" "$HOME_DIR/helper/jobs")"; fi

id="$(request status)"; mkdir -p "$HOME_DIR/helper/jobs/$id"
run_once >/dev/null
check "a job id is used once" "$(args)" "(not run)"

sed -i.bak "s/^SERVER_HELPER=.*/SERVER_HELPER='off'/" "$HOME_DIR/.env"
out="$(run_once)" && status=0 || status=$?
if [ "$status" -ne 0 ] && [[ "$out" == *"helper is off"* ]]; then pass "helper run refuses when the helper is off"
else fail "helper run refuses when the helper is off" "status=$status $out"; fi

# --- install.sh --------------------------------------------------------------------------
install_dir() {
    local dir="$WORK/$1"; shift
    mkdir -p "$dir/docker"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$dir/"
    cp "$REPO/docker/Caddyfile" "$dir/docker/"
    printf '%s\n' "$@" > "$dir/.env"
    echo "$dir"
}
installer() { local dir="$1"; shift; (cd "$dir" && PATH="$WORK/bin:$PATH" bash ./install.sh "$@" 2>&1 </dev/null); }

dir="$(install_dir community "APP_URL='http://localhost'")"
out="$(installer "$dir" --helper on)" || true
if [[ "$out" == *"comes with the Licensed Edition"* ]]; then pass "--helper on needs the Licensed Edition"; else fail "--helper on needs the Licensed Edition" "$out"; fi
out="$(installer "$dir" --helper off --no-agent)" || true
if [[ "$out" == *"--no-agent goes with --helper on"* ]]; then pass "--no-agent goes with --helper on"; else fail "--no-agent goes with --helper on" "$out"; fi
dir="$(install_dir licensed "APP_URL='http://localhost'" "OPTIONAL_GEMS='sync'")"
out="$(installer "$dir" --helper on)" || true
if [[ "$out" == *"with dcubby: dcubby helper on"* ]]; then pass "--helper on is run through dcubby"; else fail "--helper on is run through dcubby" "$out"; fi
out="$(installer "$dir" --helper sideways)" || true
if [[ "$out" == *"--helper is on or off"* ]]; then pass "--helper is on or off"; else fail "--helper is on or off" "$out"; fi

# The Compose override: the helper folder goes to the API only.
{
    sed -n '/^helper_on() {/,/^}/p' "$REPO/install.sh"
    sed -n '/^write_override() {/,/^}/p' "$REPO/install.sh"
} > "$WORK/functions.sh"
# shellcheck source=/dev/null
. "$WORK/functions.sh"
ROOT="/srv/d cubby"; OVERRIDE_FILE="$WORK/override.yml"
WATCHED_MOUNTS=""; BACKUP_HOST_PATH=""; CADDY_TLS=internal; SERVER_HELPER=on
write_override
expected='  api:
    environment:
      SERVER_HELPER_PATH: /helper
    volumes:
      - type: bind
        source: "/srv/d cubby/helper"
        target: /helper'
check "the override mounts the helper folder into the API only" "$(sed 1,2d "$OVERRIDE_FILE")" "$expected"
BACKUP_HOST_PATH=/backups/d-cubby
write_override
if grep -q '^  worker:' "$OVERRIDE_FILE" && [ "$(grep -c 'SERVER_HELPER_PATH' "$OVERRIDE_FILE")" = 1 ] && [ "$(grep -c 'BACKUP_PATH: /backups' "$OVERRIDE_FILE")" = 2 ]; then
    pass "with backups too, the worker gets the backups and not the helper"
else fail "with backups too, the worker gets the backups and not the helper" "$(cat "$OVERRIDE_FILE")"; fi
SERVER_HELPER=off; BACKUP_HOST_PATH=""
write_override
check "no override when nothing needs one" "$([ -e "$OVERRIDE_FILE" ] && echo there || echo gone)" gone

echo ""
if [ $failures -eq 0 ]; then echo "All server helper tests passed."; else echo "$failures failed."; exit 1; fi
