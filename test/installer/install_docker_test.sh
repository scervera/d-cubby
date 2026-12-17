#!/usr/bin/env bash
# Tests how install.sh installs a missing Docker, without Docker, root or a network: the PATH
# holds only stubs and the few tools the installer needs. The stub for Docker's install script
# creates a `docker` that fails its Compose check, so the installer stops right after.
#
#   test/installer/install_docker_test.sh

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }
stub() { cat > "$1"; chmod +x "$1"; }

# setup NAME UID [OS]: an install folder, and a PATH without docker, for a user with that uid.
setup() {
    DIR="$WORK/$1"; BIN="$DIR/bin"; LOG="$DIR/log"
    mkdir -p "$BIN" "$DIR/docker"; : > "$LOG"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$DIR/"
    cp "$REPO/docker/Caddyfile" "$DIR/docker/"
    local tool
    for tool in bash sh sed awk cat tr rm mktemp dirname chmod env sleep openssl df tput; do
        ln -s "$(command -v "$tool")" "$BIN/$tool"
    done
    stub "$BIN/uname" <<< "#!/bin/sh
echo ${3:-Linux}"
    stub "$BIN/id" <<< "#!/bin/sh
[ \"\$1\" = -un ] && echo tester || echo $2"
    stub "$BIN/sudo" <<< "#!/bin/sh
echo \"sudo \$*\" >> '$LOG'
STUB_ROOT=1 exec \"\$@\""
    stub "$BIN/usermod" <<< "#!/bin/sh
echo \"usermod \$*\" >> '$LOG'"
    stub "$BIN/sg" <<< "#!/bin/sh
echo \"sg \$3\" >> '$LOG'
STUB_ROOT=1 exec sh -c \"\$3\""
    # Docker's install script. The docker it makes works for root and the docker group only.
    stub "$DIR/get-docker.sh" <<< "#!/bin/sh
echo \"get-docker VERSION=\${VERSION:-} CHANNEL=\${CHANNEL:-}\" >> '$LOG'
cat > '$BIN/docker' <<'DOCKER'
#!/bin/sh
[ \"\$1\" = info ] && { [ -n \"\$STUB_ROOT\" ] || [ $2 = 0 ]; exit; }
exit 1
DOCKER
chmod +x '$BIN/docker'"
    stub "$BIN/curl" <<< "#!/bin/sh
while [ \$# -gt 0 ]; do [ \"\$1\" = -o ] && out=\"\$2\"; shift; done
cat '$DIR/get-docker.sh' > \"\$out\""
}

# run ARGS...: install.sh unattended. run_tty ANSWERS ARGS...: in a terminal, with the answers
# typed after a pause (see beta_notice_test.sh).
run() {
    local status=0
    OUT="$(cd "$DIR" && PATH="$BIN" VERSION=1 CHANNEL=beta bash ./install.sh "$@" 2>&1 </dev/null)" || status=$?
    OUT="$OUT
exit=$status"
}
run_tty() {
    local answers="$1"; shift
    local cmd="cd '$DIR' && PATH='$BIN' bash ./install.sh $*; echo exit=\$?"
    type_answers() { local a; for a in $answers; do sleep 2; printf '%s\n' "$a"; done; sleep 3; }
    if script --version >/dev/null 2>&1; then OUT="$(type_answers | script -qec "$cmd" /dev/null 2>&1 | tr -d '\r')"
    else OUT="$(type_answers | script -q /dev/null bash -c "$cmd" 2>&1 | tr -d '\r')"; fi
}
check() { if [ "$1" = true ]; then pass "$2"; else fail "$2" "$OUT
--- log
$(cat "$LOG")"; fi; }
log_has() { grep -qF -- "$1" "$LOG"; }
REACHED="Docker Compose v2 is missing"   # the check after the installation

setup unattended 0; run --non-interactive
r=false; [[ "$OUT" == *"Add --install-docker"* && "$OUT" == *"exit=1"* && ! -s "$LOG" ]] && r=true
check $r "--non-interactive never installs Docker by itself"

setup flag-root 0; run --non-interactive --install-docker
r=false; [[ "$OUT" == *"$REACHED"* ]] && log_has "get-docker VERSION= CHANNEL=" && ! log_has sudo && ! log_has usermod && r=true
check $r "--install-docker as root installs it, without sudo or the docker group"

setup flag-user 1000; run --non-interactive --install-docker --test-email "o'brien \$x@example.org"
r=false; [[ "$OUT" == *"$REACHED"* ]] && log_has "usermod -aG docker tester" && log_has "'o'\\''brien \$x@example.org'" &&
    [ "$(grep -o 'Public Beta' <<< "$OUT" | wc -l)" -eq 1 ] && r=true
check $r "as a user: joins the docker group and goes on with the same options"

setup ask-no 1000; run_tty "y n"
r=false; [[ "$OUT" == *"Install Docker?"* && "$OUT" == *"docker group"* && "$OUT" == *"doesn't recommend this script for production"* && "$OUT" == *"exit=1"* && ! -s "$LOG" ]] && r=true
check $r "an interactive install asks, and 'no' installs nothing"

setup ask-yes 1000; run_tty "y y"
r=false; [[ "$OUT" == *"Install Docker?"* && "$OUT" == *"$REACHED"* ]] && log_has get-docker && r=true
check $r "an interactive install goes on after 'yes'"

setup download 0; stub "$BIN/curl" <<< "#!/bin/sh
exit 22"; run --non-interactive --install-docker
r=false; [[ "$OUT" == *"Couldn't download Docker's install script"* && ! -s "$LOG" ]] && r=true
check $r "a failed download stops with a clear message"

setup script-fails 0; stub "$DIR/get-docker.sh" <<< "exit 1"; run --non-interactive --install-docker
r=false; [[ "$OUT" == *"Docker's install script failed"* && "$OUT" != *"stopped unexpectedly"* ]] && r=true
check $r "a failing install script stops with a clear message"

setup mac 501 Darwin; run --non-interactive --install-docker
r=false; [[ "$OUT" == *"Docker Desktop or OrbStack"* && ! -s "$LOG" ]] && r=true
check $r "on a Mac it points to Docker Desktop or OrbStack"

setup upgrade 0; printf "APP_VERSION='0.1.0'\n" > "$DIR/.env"; run --upgrade
r=false; [[ "$OUT" == *"Docker is not installed. See"* && ! -s "$LOG" ]] && r=true
check $r "an upgrade never installs Docker"

if [ "$failures" -ne 0 ]; then echo "$failures failed."; exit 1; fi
echo "All Docker installation tests passed."
