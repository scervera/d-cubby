#!/usr/bin/env bash
# Tests what install.sh offers programs such as the Mac app: --status --json, settings taken
# from the environment when unattended (--backups, --backup-offsite, --storage), the option
# checks, and the exit status of a restore that stopped with D-cubby stopped. No Docker
# needed: a stub `docker` fails every call, as when Docker isn't running.
#
#   test/installer/cli_json_test.sh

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

mkdir -p "$WORK/bin"
printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/docker"
chmod +x "$WORK/bin/docker"
# Parses JSON (python3, which macOS and CI have), printing the value at a dotted path.
json_get() { python3 -c 'import json,sys
v = json.load(sys.stdin)
for k in sys.argv[1].split("."): v = v[k]
print(json.dumps(v))' "$1"; }

# A fake install: install.sh and a .env, with the stub docker first on the PATH.
install_dir() {
    local dir="$WORK/$1"; shift
    mkdir -p "$dir/docker"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$dir/"
    cp "$REPO/docker/Caddyfile" "$dir/docker/"
    printf '%s\n' "$@" > "$dir/.env"
    echo "$dir"
}
installer() { local dir="$1"; shift; (cd "$dir" && PATH="$WORK/bin:$PATH" bash ./install.sh "$@" 2>&1 </dev/null); }

dir="$(install_dir status "APP_VERSION='0.13.0'" "APP_URL='https://dam.example.org'" "OPTIONAL_GEMS='sync'" \
    "STORAGE_PROVIDER='s3'" "S3_ENDPOINT='https://acct.r2.cloudflarestorage.com'" "S3_BUCKET='media \"one\"'" \
    "S3_SECRET_ACCESS_KEY='very-secret'" "BACKUP_HOST_PATH='/Volumes/Backup/d-cubby'" "BACKUP_PASSPHRASE='a-long-passphrase'" \
    "BACKUP_OFFSITE_ENDPOINT='https://s3.us-west-004.backblazeb2.com'" "BACKUP_OFFSITE_BUCKET='off'" \
    "BACKUP_OFFSITE_SECRET_ACCESS_KEY='other-secret'")"
status=0; out="$(cd "$dir" && PATH="$WORK/bin:$PATH" bash ./install.sh --status --json 2>/dev/null </dev/null)" || status=$?
if [ $status -eq 0 ] && [ "$(printf '%s' "$out" | json_get edition)" = '"licensed"' ] \
    && [ "$(printf '%s' "$out" | json_get running)" = false ] \
    && [ "$(printf '%s' "$out" | json_get home)" = "\"$dir\"" ] \
    && [ "$(printf '%s' "$out" | json_get url)" = '"https://dam.example.org"' ] \
    && [ "$(printf '%s' "$out" | json_get storage.description)" = '"bucket media \"one\" at acct.r2.cloudflarestorage.com"' ] \
    && [ "$(printf '%s' "$out" | json_get backups.folder)" = '"/Volumes/Backup/d-cubby"' ] \
    && [ "$(printf '%s' "$out" | json_get backups.offsite.location)" = '"s3.us-west-004.backblazeb2.com: off/d-cubby"' ] \
    && [[ "$out" != *secret* ]]; then
    pass "--status --json describes the install, escapes quotes, and gives no secret"
else fail "--status --json describes the install, escapes quotes, and gives no secret" "status=$status $out"; fi

dir="$(install_dir community "APP_URL='http://localhost'")"
out="$(cd "$dir" && PATH="$WORK/bin:$PATH" bash ./install.sh --status --json 2>/dev/null </dev/null)" || true
if [ "$(printf '%s' "$out" | json_get edition)" = '"community"' ] && [ "$(printf '%s' "$out" | json_get backups.folder)" = null ] \
    && [ "$(printf '%s' "$out" | json_get backups.configured)" = false ] \
    && [ "$(printf '%s' "$out" | json_get storage)" = '{"provider": "local", "description": "the server'"'"'s disk", "endpoint": null, "bucket": null, "region": null, "path": null, "volume": "d-cubby_storage"}' ]; then
    pass "--status --json without backups or a license"
else fail "--status --json without backups or a license" "$out"; fi

# storage_of NAME SETTING...: the storage part of the status of an install with these settings.
storage_of() {
    local dir; dir="$(install_dir "$@")"
    (cd "$dir" && PATH="${STUBS:-$WORK/bin}:$PATH" bash ./install.sh --status --json 2>/dev/null </dev/null) | json_get storage
}
expect_storage() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "$2"; fi; }

expect_storage "the storage fields of a bucket" \
    "$(storage_of r2 "STORAGE_PROVIDER='s3'" "S3_ENDPOINT='https://acct.r2.cloudflarestorage.com'" "S3_REGION='auto'" "S3_BUCKET='media'" "STORAGE_HOST_PATH='/old'")" \
    '{"provider": "s3", "description": "bucket media at acct.r2.cloudflarestorage.com", "endpoint": "https://acct.r2.cloudflarestorage.com", "bucket": "media", "region": "auto", "path": null, "volume": null}'
expect_storage "the storage fields of an Amazon S3 bucket" \
    "$(storage_of aws "STORAGE_PROVIDER='s3'" "S3_REGION='us-east-1'" "S3_BUCKET='media'")" \
    '{"provider": "s3", "description": "bucket media on AWS S3", "endpoint": null, "bucket": "media", "region": "us-east-1", "path": null, "volume": null}'
expect_storage "the storage fields of a folder" "$(storage_of folder "STORAGE_HOST_PATH='/srv/files'" "S3_ENDPOINT='https://old.example.org'")" \
    '{"provider": "local", "description": "the server'"'"'s disk (/srv/files)", "endpoint": null, "bucket": null, "region": null, "path": "/srv/files", "volume": null}'
expect_storage "credentials in the endpoint are left out, of the description too" \
    "$(storage_of credentials "STORAGE_PROVIDER='s3'" "S3_ENDPOINT='https://key:s/cr@t@minio.example.org:9000/base'" "S3_BUCKET='media'")" \
    '{"provider": "s3", "description": "bucket media at minio.example.org:9000", "endpoint": "https://minio.example.org:9000/base", "bucket": "media", "region": null, "path": null, "volume": null}'
out="$(cd "$(install_dir offsite "BACKUP_OFFSITE_ENDPOINT='https://key:hidden@backup.example.org'" "BACKUP_OFFSITE_BUCKET='off'")" \
    && PATH="$WORK/bin:$PATH" bash ./install.sh --status --json 2>/dev/null </dev/null | json_get backups.offsite.location)"
expect_storage "nor are they in the off-site location" "$out" '"backup.example.org: off/d-cubby"'

# A Docker volume's folder: on Linux with its own Docker, not with Docker Desktop or on a Mac.
volume_path() {
    STUBS="$WORK/stubs-$1-$2"; mkdir -p "$STUBS"
    printf '#!/bin/sh\necho %s\n' "$1" > "$STUBS/uname"
    printf '#!/bin/sh\ncase "$*" in "info "*) echo "%s" ;; "volume inspect "*_storage) echo /var/lib/docker/volumes/d-cubby_storage/_data ;; *) exit 1 ;; esac\n' "$3" > "$STUBS/docker"
    chmod +x "$STUBS/uname" "$STUBS/docker"
    storage_of "volume-$1-$2" "APP_URL='http://localhost'" | json_get path
}
out="$(volume_path Linux engine "Ubuntu 24.04 LTS") $(volume_path Linux desktop "Docker Desktop") $(volume_path Darwin desktop "Docker Desktop")"
expect_storage "a Docker volume's folder is given only where the host has it" "$out" '"/var/lib/docker/volumes/d-cubby_storage/_data" null null'

opts="$(install_dir options "APP_URL='http://localhost'")"
out="$(installer "$opts" --status)" || true
if [[ "$out" == *"--status needs --json"* ]]; then pass "--status needs --json"; else fail "--status needs --json" "$out"; fi
out="$(installer "$opts" --backups --json)" || true
if [[ "$out" == *"--json goes with"* ]]; then pass "--json only goes with the commands that print it"; else fail "--json only goes with the commands that print it" "$out"; fi
out="$(installer "$opts" --restore --off)" || true
if [[ "$out" == *"--off goes with --backup-offsite"* ]]; then pass "--off only goes with --backup-offsite"; else fail "--off only goes with --backup-offsite" "$out"; fi
out="$(installer "$opts" --show-backup)" || true
if [[ "$out" == *"--show-backup needs --json"* ]]; then pass "--show-backup needs --json"; else fail "--show-backup needs --json" "$out"; fi

# The functions, loaded from install.sh.
{
    sed -n '/^load_env_file() {/,/^}/p' "$REPO/install.sh"
    sed -n '/^ENV_INPUT_KEYS="/,/^done$/p' "$REPO/install.sh"
    for fn in take_env_settings json_string; do sed -n "/^$fn() {/,/^}/p" "$REPO/install.sh"; done
} > "$WORK/functions.sh"
grep -q '^take_env_settings() {' "$WORK/functions.sh" || { echo "FAIL couldn't load the functions from install.sh"; exit 1; }

# run 'CODE' [VAR=value...]: the code with the functions loaded, as an unattended run with
# the given environment and a .env that names another bucket and folder.
run() {
    local code="$1"; shift
    env "$@" bash -c '
        set -Eeo pipefail
        . "$1"
        INTERACTIVE="${INTERACTIVE:-false}"
        BACKUP_HOST_PATH=/old; BACKUP_PASSPHRASE=old-passphrase-1
        S3_ENDPOINT=https://old.example.org; S3_BUCKET=old; S3_FORCE_PATH_STYLE=false; STORAGE_HOST_PATH=/srv/files
        eval "$2"' _ "$WORK/functions.sh" "$code" 2>&1 || true
}

out="$(run 'take_env_settings BACKUP_HOST_PATH BACKUP_PASSPHRASE; echo "$BACKUP_HOST_PATH|$BACKUP_PASSPHRASE"' \
    BACKUP_HOST_PATH=/Volumes/New BACKUP_PASSPHRASE=new-passphrase-2)"
if [ "$out" = "/Volumes/New|new-passphrase-2" ]; then
    pass "unattended, settings in the environment win over .env"
else fail "unattended, settings in the environment win over .env" "$out"; fi

out="$(run 'take_env_settings BACKUP_HOST_PATH; echo "$BACKUP_HOST_PATH"' INTERACTIVE=true BACKUP_HOST_PATH=/Volumes/New)"
if [ "$out" = "/old" ]; then pass "in a terminal, the environment is ignored"; else fail "in a terminal, the environment is ignored" "$out"; fi

out="$(run 'take_env_settings S3_ENDPOINT S3_BUCKET S3_FORCE_PATH_STYLE STORAGE_HOST_PATH; echo "$S3_ENDPOINT|$S3_BUCKET|$S3_FORCE_PATH_STYLE|$STORAGE_HOST_PATH"' \
    S3_ENDPOINT=https://s3.us-west-004.backblazeb2.com STORAGE_HOST_PATH=)"
if [ "$out" = "https://s3.us-west-004.backblazeb2.com|old||" ]; then
    pass "only the settings given are taken (an empty one too), and a new endpoint's path style is worked out again"
else fail "only the settings given are taken (an empty one too), and a new endpoint's path style is worked out again" "$out"; fi

out="$(run 'take_env_settings STORAGE_PROVIDER; echo "[${STORAGE_PROVIDER:-unset}]"' NOT_LISTED=1)"
if [ "$out" = "[unset]" ]; then pass "a setting not in the environment stays as it was"; else fail "a setting not in the environment stays as it was" "$out"; fi

out="$(run 'json_string "a\"b\\c
d	e"')"
if [ "$out" = '"a\"b\\c\nd\te"' ]; then pass "JSON strings escape quotes, backslashes, newlines and tabs"
else fail "JSON strings escape quotes, backslashes, newlines and tabs" "$out"; fi

# A restore that fails once D-cubby is stopped exits with 3, by die or by an unexpected error.
{
    printf 'RED=""; NC=""; PENDING_FILE=""; PROBE_FILE=""; WORK_DIR=""\n'
    grep '^die()' "$REPO/install.sh"
    grep '^DIE_STATUS=1$' "$REPO/install.sh"
    grep "^trap '__status=" "$REPO/install.sh"
} > "$WORK/exit.sh"
exit_status() { local status=0; bash -c "set -Eeo pipefail; . '$WORK/exit.sh'; $1" >/dev/null 2>&1 || status=$?; echo "$status"; }
if [ "$(exit_status 'die nothing changed')" = 1 ] && [ "$(exit_status 'DIE_STATUS=3; die stopped')" = 3 ] \
    && [ "$(exit_status 'DIE_STATUS=3; false')" = 3 ] && [ "$(exit_status 'DIE_STATUS=3; DIE_STATUS=1; exit 0')" = 0 ] \
    && [ "$(exit_status 'exit 2')" = 2 ]; then
    pass "exit status 3 once a restore has stopped D-cubby, 1 before, 2 and 0 as they are"
else fail "exit status 3 once a restore has stopped D-cubby, 1 before, 2 and 0 as they are" \
    "$(exit_status 'die x') $(exit_status 'DIE_STATUS=3; die x') $(exit_status 'DIE_STATUS=3; false') $(exit_status 'exit 2')"; fi

echo ""
if [ "$failures" -gt 0 ]; then echo "$failures failed"; exit 1; fi
echo "all passed"
