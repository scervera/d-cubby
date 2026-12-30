#!/usr/bin/env bash
# Tests what install.sh says when Docker can't download the images because of a saved
# registry sign-in that's wrong or expired. No Docker needed: a stub `docker` refuses every
# download, as a registry does, and has none of the images.
#
#   test/installer/registry_login_test.sh
#
# Checks: every image is downloaded before anything starts, Caddy and PostgreSQL included
# (they used to be left to 'docker compose up', which ended the installer with "stopped
# unexpectedly"); the message names the saved sign-ins and the docker logout to run; with no
# saved sign-in it names the usual causes instead.

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

mkdir -p "$WORK/bin"
cat > "$WORK/bin/docker" <<'STUB'
#!/bin/sh
echo "docker $*" >> "$DOCKER_LOG"
case "$1" in info|version) exit 0 ;; image|ps|volume|network) exit 1 ;; esac
[ "$1" = compose ] || exit 1
[ "$2" = version ] && exit 0
case " $* " in
    *" config --services "*) printf 'postgres\napi\ndav\nweb\nworker\ncaddy\n'; exit 0 ;;
    *" config --images "*) printf 'ghcr.io/scervera/d-cubby-web:latest\npostgres:17\ncaddy:2\n'; exit 0 ;;
    *" pull "*) echo "Error response from daemon: authentication required - incorrect username or password" >&2; exit 1 ;;
    *" up "*) echo "up was run" >&2; exit 1 ;;
esac
exit 0
STUB
chmod +x "$WORK/bin/docker"
export COMPOSE_PROJECT_NAME=d-cubby-installer-test

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }

fresh_dir() {
    local dir="$WORK/$1"
    mkdir -p "$dir/docker"
    cp "$REPO/install.sh" "$REPO/docker-compose.yml" "$REPO/.env.example" "$dir/"
    cp "$REPO/docker/Caddyfile" "$dir/docker/"
    echo "$dir"
}

# run_install DIR DOCKER_CONFIG_JSON: an unattended install; prints its output and the docker
# commands it ran, with the exit status last.
run_install() {
    local dir="$1" status=0 out
    mkdir -p "$dir/docker-config"
    printf '%s' "$2" > "$dir/docker-config/config.json"
    out="$(cd "$dir" && PATH="$WORK/bin:$PATH" DOCKER_CONFIG="$dir/docker-config" DOCKER_LOG="$dir/docker.log" \
        APP_HOST=localhost bash ./install.sh --non-interactive --skip-tests 2>&1 </dev/null)" || status=$?
    printf '%s\n--- docker calls\n%s\nexit=%s\n' "$out" "$(cat "$dir/docker.log" 2>/dev/null)" "$status"
}

dir="$(fresh_dir both)"
out="$(run_install "$dir" '{"auths":{"ghcr.io":{"auth":"eA=="},"https://index.docker.io/v1/":{"auth":"eQ=="}}}')"
if [[ "$out" == *"saved sign-ins for: ghcr.io, Docker Hub"* && "$out" == *"docker logout ghcr.io"* \
        && "$out" == *"couldn't download the images"* && "$out" == *"exit=1"* ]]; then
    pass "a refused download names the saved sign-ins and how to sign out"
else fail "a refused download names the saved sign-ins and how to sign out" "$out"; fi

if [[ "$out" == *" pull --quiet "*caddy* && "$out" == *" pull --quiet "*postgres* && "$out" != *"up was run"* \
        && "$out" != *"stopped unexpectedly"* ]]; then
    pass "Caddy and PostgreSQL are downloaded before anything starts"
else fail "Caddy and PostgreSQL are downloaded before anything starts" "$out"; fi

dir="$(fresh_dir hub)"
out="$(run_install "$dir" '{"auths":{"docker.io":{}},"credsStore":"desktop"}')"
if [[ "$out" == *"saved sign-ins for: Docker Hub."* && "$out" != *"logout ghcr.io"* && "$out" == *"    docker logout"* ]]; then
    pass "a Docker Hub sign-in alone gets docker logout"
else fail "a Docker Hub sign-in alone gets docker logout" "$out"; fi

dir="$(fresh_dir none)"
out="$(run_install "$dir" '{"auths":{}}')"
if [[ "$out" == *"no internet connection"* && "$out" != *"docker logout"* && "$out" == *"exit=1"* ]]; then
    pass "with no saved sign-in it names the usual causes"
else fail "with no saved sign-in it names the usual causes" "$out"; fi

[ "$failures" -eq 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
