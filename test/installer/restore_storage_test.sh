#!/usr/bin/env bash
# Tests how install.sh decides where a restored library keeps its files (--migrate-storage):
# which settings a restore keeps, when it asks or stops, and that it tests this server's
# storage before changing anything. No Docker needed: the functions are loaded from
# install.sh, with the storage test stubbed.
#
#   test/installer/restore_storage_test.sh

# The functions under test read the settings set here, and the code given to run is expanded
# there, which ShellCheck can't see; the stubs are called by those functions:
# shellcheck disable=SC2034,SC2016,SC2329

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }

# The installer's pieces under test, and what they call.
{
    sed -n '/^load_env_file() {/,/^}/p' "$REPO/install.sh"
    sed -n '/^SERVER_KEYS="/,/JOB_CONCURRENCY"$/p' "$REPO/install.sh"
    sed -n '/^STORAGE_KEYS="/,/S3_DIRECT_UPLOADS"$/p' "$REPO/install.sh"
    for fn in apply_restored_settings without_credentials storage_description storage_identity choose_restore_storage; do
        sed -n "/^$fn() {/,/^}/p" "$REPO/install.sh"
    done
} > "$WORK/functions.sh"
grep -q '^choose_restore_storage() {' "$WORK/functions.sh" || { echo "FAIL couldn't load the functions from install.sh"; exit 1; }

# A settings file saved in a backup: files in an R2 bucket, with email.
cat > "$WORK/backup.env" <<'ENV'
APP_URL='https://old.example.org'
STORAGE_PROVIDER='s3'
S3_ENDPOINT='https://acct.r2.cloudflarestorage.com'
S3_REGION='auto'
S3_BUCKET='old-files'
S3_ACCESS_KEY_ID='r2-key'
S3_SECRET_ACCESS_KEY='r2-secret'
SMTP_HOST='smtp.example.org'
ENV

# run 'SHELL CODE': runs it with the functions loaded, as a non-interactive restore on a
# server that keeps its files in a Backblaze bucket. Prints its output and exit=STATUS.
run() {
    local status=0
    (
        set -Eeo pipefail
        BOLD=""; NC=""
        die() { echo "DIE: $*"; exit 1; }
        info() { echo "$*"; }
        cli_hint() { echo "dcubby $1"; }
        run_check() { echo "CHECKED $1"; [ "${CHECK_FAILS:-}" != 1 ]; }
        # shellcheck disable=SC1091
        . "$WORK/functions.sh"
        INTERACTIVE=false; MIGRATE_STORAGE="${MIGRATE:-false}"
        APP_URL='https://new.example.org'; STORAGE_PROVIDER=s3; STORAGE_HOST_PATH=""
        S3_ENDPOINT='https://s3.us-west-004.backblazeb2.com'; S3_REGION='us-west-004'; S3_BUCKET='new-files'
        S3_ACCESS_KEY_ID='b2-key'; S3_SECRET_ACCESS_KEY='b2-secret'; SMTP_HOST=""
        eval "$1"
    ) 2>&1 || status=$?
    echo "exit=$status"
}

out="$(run 'apply_restored_settings "$WORK/backup.env"; echo "$APP_URL $S3_BUCKET $S3_ACCESS_KEY_ID $SMTP_HOST"')"
if [[ "$out" == *"https://new.example.org old-files r2-key smtp.example.org"* ]]; then
    pass "restoring settings brings back the backup's storage, and keeps this server's address"
else fail "restoring settings brings back the backup's storage, and keeps this server's address" "$out"; fi

out="$(MIGRATE=true run 'apply_restored_settings "$WORK/backup.env"; echo "$APP_URL $STORAGE_PROVIDER $S3_ENDPOINT $S3_BUCKET $S3_ACCESS_KEY_ID $S3_SECRET_ACCESS_KEY $SMTP_HOST"')"
if [[ "$out" == *"https://new.example.org s3 https://s3.us-west-004.backblazeb2.com new-files b2-key b2-secret smtp.example.org"* ]]; then
    pass "--migrate-storage keeps this server's storage and restores the other settings"
else fail "--migrate-storage keeps this server's storage and restores the other settings" "$out"; fi

out="$(run 'storage_description; STORAGE_PROVIDER=s3 S3_ENDPOINT="" S3_BUCKET=b storage_description; STORAGE_PROVIDER=local STORAGE_HOST_PATH=/srv/files storage_description')"
if [[ "$out" == *"bucket new-files at s3.us-west-004.backblazeb2.com"* && "$out" == *"bucket b on AWS S3"* \
      && "$out" == *"the server's disk (/srv/files)"* ]]; then
    pass "describes a bucket, an AWS bucket and the disk"
else fail "describes a bucket, an AWS bucket and the disk" "$out"; fi

out="$(MIGRATE=true run 'choose_restore_storage s3 "$WORK/backup.env"; echo "migrate=$MIGRATE_STORAGE"')"
if [[ "$out" == *"The library moves into bucket new-files"* && "$out" == *"CHECKED storage"* && "$out" == *"migrate=true"* && "$out" == *"exit=0"* ]]; then
    pass "--migrate-storage tests this server's storage before restoring"
else fail "--migrate-storage tests this server's storage before restoring" "$out"; fi

out="$(MIGRATE=true CHECK_FAILS=1 run 'choose_restore_storage s3; echo reached')"
if [[ "$out" == *"DIE: This server's storage doesn't work"* && "$out" == *"Nothing changed."* && "$out" != *reached* && "$out" == *"exit=1"* ]]; then
    pass "stops, changing nothing, when this server's storage doesn't work"
else fail "stops, changing nothing, when this server's storage doesn't work" "$out"; fi

out="$(run 'choose_restore_storage local; echo reached')"
if [[ "$out" == *"a server's disk"* && "$out" == *"DIE: Add --migrate-storage"* && "$out" != *reached* ]]; then
    pass "a backup from the disk, restored into a bucket unattended, asks for --migrate-storage"
else fail "a backup from the disk, restored into a bucket unattended, asks for --migrate-storage" "$out"; fi

out="$(run 'choose_restore_storage s3; echo "migrate=$MIGRATE_STORAGE"')"
if [[ "$out" == *"migrate=false"* && "$out" != *CHECKED* && "$out" == *"exit=0"* ]]; then
    pass "a backup from a bucket restores into this server's bucket without moving anything"
else fail "a backup from a bucket restores into this server's bucket without moving anything" "$out"; fi

out="$(run 'choose_restore_storage "" ; echo "migrate=$MIGRATE_STORAGE"')"
if [[ "$out" == *"migrate=false"* && "$out" == *"exit=0"* ]]; then
    pass "a backup that doesn't say where its files were restores as before"
else fail "a backup that doesn't say where its files were restores as before" "$out"; fi

out="$(run 'choose_restore_storage s3 "$WORK/backup.env"; echo "migrate=$MIGRATE_STORAGE"')"
if [[ "$out" == *"migrate=false"* && "$out" != *CHECKED* && "$out" == *"exit=0"* ]]; then
    pass "restoring settings unattended brings back the backup's bucket unless asked to migrate"
else fail "restoring settings unattended brings back the backup's bucket unless asked to migrate" "$out"; fi

status=0; out="$(cd "$WORK" && bash "$REPO/install.sh" --migrate-storage 2>&1 </dev/null)" || status=$?
if [[ "$out" == *"--migrate-storage goes with --restore"* && $status -ne 0 ]]; then
    pass "--migrate-storage only goes with --restore"
else fail "--migrate-storage only goes with --restore" "$out"; fi

echo ""
if [ "$failures" -gt 0 ]; then echo "$failures failed"; exit 1; fi
echo "all passed"
