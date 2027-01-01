#!/usr/bin/env bash
# Tests that D-cubby stops before Docker does when a folder it uses isn't there, most often
# because it's on a drive that isn't connected: install.sh --check-folders, --upgrade (stops
# before downloading or saving anything) and dcubby start. No Docker needed: a stub `docker`
# answers every call and records it.
#
#   test/installer/missing_drive_test.sh

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }
check() {  # check NAME OUTPUT CONDITION... — passes when the CONDITION command succeeds
    local name="$1" out="$2"; shift 2
    if "$@"; then pass "$name"; else fail "$name" "$out"; fi
}
expect() {  # expect NAME OUTPUT TEXT — OUTPUT contains TEXT
    case "$2" in *"$3"*) pass "$1" ;; *) fail "$1 (no \"$3\")" "$2" ;; esac
}

mkdir -p "$WORK/bin"
cat > "$WORK/bin/docker" <<STUB
#!/bin/sh
echo "\$*" >> "$WORK/docker.log"
exit 0
STUB
chmod +x "$WORK/bin/docker"

# A fake install: the release files and a .env, with the stub docker first on the PATH.
install_dir() {
    local dir="$WORK/$1"; shift
    mkdir -p "$dir/docker"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$dir/"
    cp "$REPO/docker/Caddyfile" "$dir/docker/"
    printf '%s\n' "$@" > "$dir/.env"
    echo "$dir"
}
installer() { local dir="$1"; shift; (cd "$dir" && PATH="$WORK/bin:$PATH" bash ./install.sh "$@" 2>&1 </dev/null); }

# A drive name no machine has, so its folders are always missing.
DRIVE="No Such Drive $$"
mkdir -p "$WORK/files" "$WORK/inbox"

# Everything there: nothing to say.
dir="$(install_dir present "APP_VERSION='0.13.0'" "STORAGE_HOST_PATH='$WORK/files'" \
    "WATCHED_MOUNTS='inbox=$WORK/inbox'")"
status=0; out="$(installer "$dir" --check-folders)" || status=$?
check "--check-folders: every folder there, says nothing (exit $status)" "$out" test "$status:$out" = "0:"

# The files and a watched folder on a drive that isn't connected, backups in a deleted folder.
dir="$(install_dir missing "APP_VERSION='0.13.0'" "STORAGE_HOST_PATH='/Volumes/$DRIVE/d-cubby-files'" \
    "WATCHED_MOUNTS='inbox=/Volumes/$DRIVE/d-cubby-inbox,local=$WORK/inbox'" \
    "BACKUP_HOST_PATH='$WORK/gone/backups'")"
status=0; out="$(installer "$dir" --check-folders)" || status=$?
check "--check-folders: a missing folder exits 1 (exit $status)" "$out" test "$status" = 1
expect "--check-folders: names the files folder and its drive" "$out" "Files:          /Volumes/$DRIVE/d-cubby-files  (drive \"$DRIVE\" isn't connected)"
expect "--check-folders: names the watched folder" "$out" "Watched folder: /Volumes/$DRIVE/d-cubby-inbox"
expect "--check-folders: names the backup folder" "$out" "Backups:        $WORK/gone/backups"
case "$out" in *"$WORK/inbox"*) fail "--check-folders: lists a folder that's there" "$out" ;; *) pass "--check-folders: leaves out folders that are there" ;; esac
expect "--check-folders: the drive once, and how to go on" "$out" "Connect the drive \"$DRIVE\", then run: docker compose up -d"
expect "--check-folders: how to stop using the others" "$out" "./install.sh --backups or ./install.sh --watchers"

# Only a folder that isn't on a drive: no drive named.
dir="$(install_dir no-drive "APP_VERSION='0.13.0'" "BACKUP_HOST_PATH='$WORK/gone/backups'")"
status=0; out="$(installer "$dir" --check-folders)" || status=$?
expect "--check-folders: no drive to name" "$out" "If a folder is on a drive, connect the drive. Then run:"

# An upgrade stops before downloading or saving anything.
dir="$(install_dir upgrade "APP_VERSION='0.12.2'" "STORAGE_HOST_PATH='/Volumes/$DRIVE/d-cubby-files'")"
echo "0.13.4" > "$dir/VERSION"
before="$(cat "$dir/.env")"
: > "$WORK/docker.log"
status=0; out="$(installer "$dir" --upgrade)" || status=$?
check "--upgrade: stops with exit 1 (exit $status)" "$out" test "$status" = 1
expect "--upgrade: says to run it again" "$out" "then run: the same command again"
check "--upgrade: settings unchanged" "$(cat "$dir/.env")" test "$(cat "$dir/.env")" = "$before" -a ! -e "$dir/.env.bak"
if grep -q -e pull -e ' up ' "$WORK/docker.log"; then fail "--upgrade: asked Docker to download or start" "$(cat "$WORK/docker.log")"
else pass "--upgrade: nothing downloaded or started"; fi

# dcubby start asks first, and never reaches docker compose up.
dir="$(install_dir cli "APP_VERSION='0.13.0'" "STORAGE_HOST_PATH='/Volumes/$DRIVE/d-cubby-files'")"
: > "$WORK/docker.log"
status=0
out="$(cd "$WORK" && PATH="$WORK/bin:$PATH" HOME="$WORK/home" bash "$REPO/dcubby" --home "$dir" start 2>&1 </dev/null)" || status=$?
check "dcubby start: stops with exit 1 (exit $status)" "$out" test "$status" = 1
expect "dcubby start: names the drive" "$out" "drive \"$DRIVE\" isn't connected"
expect "dcubby start: says to start again" "$out" "then run: dcubby start"
if grep -q ' up' "$WORK/docker.log"; then fail "dcubby start: ran docker compose up" "$(cat "$WORK/docker.log")"
else pass "dcubby start: docker compose up not run"; fi

echo ""
if [ "$failures" -eq 0 ]; then echo "All passed."; else echo "$failures failed."; exit 1; fi
