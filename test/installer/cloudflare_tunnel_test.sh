#!/usr/bin/env bash
# Tests install.sh's answer "A domain name through a Cloudflare Tunnel already on this
# server", without a network: the installer's functions are loaded without running it.
#
#   test/installer/cloudflare_tunnel_test.sh
#
# Checks: an unattended install with CADDY_TLS=tunnel gets an https:// address, plain HTTP
# inside, port 80 unless HTTP_PORT says otherwise, and no Bonjour; a bad port stops it;
# reconfiguring keeps the domain and port; the Compose override publishes Caddy on
# 127.0.0.1 only, with or without attached folders, and goes away with the tunnel; and,
# when Docker Compose is installed, Compose reads the override that way.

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

# --- The installer's functions, without running it ----------------------------------------
cd "$WORK"
# Everything before the first mode handler is definitions and option parsing.
# shellcheck disable=SC2016  # the $ is the regex's, not the shell's
sed -n '1,/^if \[ "\$MODE" = ca-cert \]; then$/p' "$REPO/install.sh" | sed '$d' > functions.sh
set --
# shellcheck disable=SC1091
source ./functions.sh >/dev/null
set +e +o pipefail
trap - ERR
trap 'rm -rf "$WORK"' EXIT
# No DNS lookups in tests.
resolve_names() { echo "104.16.0.1 "; }

# Runs configure_address unattended in a subshell and prints the settings it chose.
address() {  # address VAR=VALUE...
    (
        INTERACTIVE=false; FRESH_INSTALL=false
        APP_DOMAIN=""; APP_HOST=""; APP_URL=""; CADDY_TLS=""; CADDY_SITE_ADDRESS=""; HTTP_PORT=""
        BONJOUR=on; BONJOUR_NAME=x
        for kv in "$@"; do printf -v "${kv%%=*}" '%s' "${kv#*=}"; done
        # die exits the shell it runs in: try it in its own first.
        (configure_address >/dev/null 2>&1) || { echo "exit=$?"; exit 0; }
        configure_address >/dev/null 2>&1
        echo "$CADDY_TLS $CADDY_SITE_ADDRESS $APP_URL $HTTP_PORT $RAILS_DISABLE_SSL $BONJOUR"
    )
}

expect "unattended: a tunnel install gets https://, plain HTTP inside and port 80" \
    "$(address APP_DOMAIN=dam.example.org CADDY_TLS=tunnel)" \
    "tunnel :80 https://dam.example.org 80 false off"
expect "unattended: HTTP_PORT picks the port" \
    "$(address APP_DOMAIN=Dam.Example.org CADDY_TLS=tunnel HTTP_PORT=8080)" \
    "tunnel :80 https://dam.example.org 8080 false off"
expect "unattended: a port that isn't a number stops it" \
    "$(address APP_DOMAIN=dam.example.org CADDY_TLS=tunnel HTTP_PORT=eighty)" "exit=1"
expect "unattended: a port over 65535 stops it" \
    "$(address APP_DOMAIN=dam.example.org CADDY_TLS=tunnel HTTP_PORT=70000)" "exit=1"
expect "reconfigure: a tunnel install keeps its domain (from APP_URL) and port" \
    "$(address CADDY_TLS=tunnel CADDY_SITE_ADDRESS=:80 APP_URL=https://dam.example.org HTTP_PORT=8080)" \
    "tunnel :80 https://dam.example.org 8080 false off"
expect "the proxy answer is unchanged" \
    "$(address APP_DOMAIN=dam.example.org CADDY_TLS=auto | cut -d' ' -f1-3)" \
    "auto dam.example.org https://dam.example.org"

# Interactive: choosing the tunnel answer from a plain domain install keeps the domain.
out="$( (INTERACTIVE=true; FRESH_INSTALL=false; APP_DOMAIN=""; APP_HOST=""
         CADDY_TLS=auto; CADDY_SITE_ADDRESS=dam.example.org; APP_URL=https://dam.example.org; HTTP_PORT=80
         configure_address >/dev/null 2>&1
         echo "$CADDY_TLS $APP_URL $HTTP_PORT") < <(printf '3\n\n8080\n') )"
expect "interactive: from a domain install, the tunnel answer keeps the domain" \
    "$out" "tunnel https://dam.example.org 8080"

# --- The Compose override -----------------------------------------------------------------
override() {  # override VAR=VALUE... — prints the override file, or "none"
    (
        OVERRIDE_FILE="$WORK/override.yml"; rm -f "$OVERRIDE_FILE"
        WATCHED_MOUNTS=""; BACKUP_HOST_PATH=""; CADDY_TLS=""; HTTP_PORT=""
        for kv in "$@"; do printf -v "${kv%%=*}" '%s' "${kv#*=}"; done
        write_override
        if [ -f "$OVERRIDE_FILE" ]; then cat "$OVERRIDE_FILE"; else echo none; fi
    )
}

out="$(override CADDY_TLS=tunnel HTTP_PORT=8080)"
if printf '%s\n' "$out" | grep -q '^    ports: !override$' && printf '%s\n' "$out" | grep -q '"127.0.0.1:8080:80"' &&
   ! printf '%s\n' "$out" | grep -q '443'; then
    pass "a tunnel publishes Caddy on 127.0.0.1 only, without 443"
else
    fail "a tunnel publishes Caddy on 127.0.0.1 only, without 443" "$out"
fi
out="$(override CADDY_TLS=tunnel HTTP_PORT=80 WATCHED_MOUNTS=photos=/srv/photos)"
if printf '%s\n' "$out" | grep -q '"127.0.0.1:80:80"' && printf '%s\n' "$out" | grep -q 'target: /watched/photos'; then
    pass "a tunnel and attached folders share the override"
else
    fail "a tunnel and attached folders share the override" "$out"
fi
expect "without a tunnel or folders, there's no override" "$(override CADDY_TLS=auto HTTP_PORT=80)" "none"
out="$(override CADDY_TLS=cloudflare WATCHED_MOUNTS=photos=/srv/photos)"
if printf '%s\n' "$out" | grep -q 'caddy:'; then
    fail "without a tunnel, Caddy's ports are left alone" "$out"
else
    pass "without a tunnel, Caddy's ports are left alone"
fi

# Compose reads the override as meant: one port, on 127.0.0.1.
if docker compose version >/dev/null 2>&1; then
    (CADDY_TLS=tunnel; HTTP_PORT=8080; WATCHED_MOUNTS=""; BACKUP_HOST_PATH=""
     OVERRIDE_FILE="$WORK/docker-compose.override.yml"; write_override)
    out="$(cd "$REPO" && HTTP_PORT=8080 docker compose -f docker-compose.yml -f "$WORK/docker-compose.override.yml" \
        config --format json 2>&1 | python3 -c '
import json, sys
ports = json.load(sys.stdin)["services"]["caddy"]["ports"]
print(" ".join("%s:%s:%s" % (p.get("host_ip", ""), p["published"], p["target"]) for p in ports))' 2>&1)"
    expect "Compose publishes only 127.0.0.1:8080 for Caddy" "$out" "127.0.0.1:8080:80"
else
    echo "skip Compose isn't installed: the override isn't read by Compose here"
fi

echo ""
if [ "$failures" -eq 0 ]; then echo "All Cloudflare Tunnel tests passed."; else echo "$failures failed."; exit 1; fi
