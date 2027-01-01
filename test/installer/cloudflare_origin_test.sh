#!/usr/bin/env bash
# Tests install.sh's checks of a Cloudflare Origin Certificate, without Docker or a network:
# test certificates come from a stand-in authority with Cloudflare's Origin CA name, and the
# installer's functions are loaded without running it.
#
#   test/installer/cloudflare_origin_test.sh
#
# Checks: a matching pair is accepted; a wrong key, another domain, another authority, an
# expired certificate and a non-certificate are refused with the reason; interactive installs
# take the certificate and key pasted in; unattended installs take the files from
# --origin-cert/--origin-key and stop without them.

# The installer's functions read the settings set here, which ShellCheck can't see:
# shellcheck disable=SC2034,SC2030,SC2031  # each test sets its settings in its own subshell

set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; printf '%s\n' "$2" | sed 's/^/     | /'; failures=$((failures + 1)); }

# --- Test certificates ------------------------------------------------------------------
cd "$WORK"
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 30 \
    -subj "/C=US/O=CloudFlare, Inc./OU=CloudFlare Origin SSL Certificate Authority" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout origin.key -out origin.csr -subj "/CN=CloudFlare Origin Certificate" 2>/dev/null
printf 'subjectAltName=DNS:*.example.org,DNS:example.org\n' > san.cnf
openssl x509 -req -in origin.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 30 -extfile san.cnf -out origin.crt 2>/dev/null
openssl genrsa -out other.key 2048 2>/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -keyout self.key -out self.crt -days 30 -subj "/CN=dam.example.org" 2>/dev/null
# Expired: signed for one day, starting two days ago (openssl x509 can't backdate; the ca
# command can).
mkdir -p ca/new && : > ca/index.txt && echo 01 > ca/serial
cat > ca.cnf <<'EOF'
[ca]
default_ca = test
[test]
dir = ca
database = ca/index.txt
serial = ca/serial
new_certs_dir = ca/new
default_md = sha256
policy = any
copy_extensions = none
x509_extensions = san
[any]
commonName = optional
[san]
subjectAltName = DNS:*.example.org
EOF
start="$(date -u -d '2 days ago' '+%y%m%d%H%M%SZ' 2>/dev/null || date -u -v-2d '+%y%m%d%H%M%SZ')"
end="$(date -u -d '1 day ago' '+%y%m%d%H%M%SZ' 2>/dev/null || date -u -v-1d '+%y%m%d%H%M%SZ')"
openssl ca -batch -config ca.cnf -cert ca.crt -keyfile ca.key -in origin.csr -out expired.crt \
    -startdate "$start" -enddate "$end" >/dev/null 2>&1

# --- The installer's functions, without running it ----------------------------------------
# Everything before the first mode handler is definitions and option parsing.
# shellcheck disable=SC2016  # the $ is the regex's, not the shell's
sed -n '1,/^if \[ "\$MODE" = ca-cert \]; then$/p' "$REPO/install.sh" | sed '$d' > functions.sh
set --
# shellcheck disable=SC1091
source ./functions.sh >/dev/null
set +e +o pipefail
trap - ERR
trap 'rm -rf "$WORK"' EXIT

check() {  # check NAME CERT KEY DOMAIN EXPECTED ("" = accepted)
    local got
    got="$(origin_problem "$(cat "$2")" "$(cat "$3")" "$4")"
    if [ "$got" = "$5" ]; then pass "$1"; else fail "$1" "expected: ${5:-(accepted)}
got:      ${got:-(accepted)}"; fi
}

check "a matching Origin Certificate is accepted" origin.crt origin.key dam.example.org ""
check "the wildcard's own domain is covered" origin.crt origin.key example.org ""
check "a wildcard covers one level only" origin.crt origin.key a.b.example.org \
    "it is for *.example.org example.org, not a.b.example.org"
check "another domain is refused" origin.crt origin.key dam.other.org \
    "it is for *.example.org example.org, not dam.other.org"
check "a key from another pair is refused" origin.crt other.key dam.example.org \
    "the private key doesn't belong to the certificate"
check "a certificate from another authority is refused" self.crt self.key dam.example.org \
    "it isn't a Cloudflare Origin Certificate"
check "a key given as the certificate is refused" origin.key origin.key dam.example.org \
    "the certificate isn't a PEM certificate"
check "an expired certificate is refused" expired.crt origin.key dam.example.org "it has expired"

# Unattended: the files come from the options, and are kept base64 in .env's settings.
out="$( (INTERACTIVE=false; ORIGIN_CERT_OPT="$WORK/origin.crt"; ORIGIN_KEY_OPT="$WORK/origin.key"
         configure_origin_cert dam.example.org >/dev/null 2>&1
         printf '%s' "$CLOUDFLARE_ORIGIN_CERT" | openssl base64 -d -A | cmp -s - "$WORK/origin.crt" && echo same) )"
if [ "$out" = same ]; then pass "unattended: --origin-cert/--origin-key are read and kept"; else fail "unattended: --origin-cert/--origin-key are read and kept" "$out"; fi

# Relative names are read from where the command was typed, not the install folder.
out="$( (INTERACTIVE=false; CALLER_DIR="$WORK"; cd /
         CLOUDFLARE_ORIGIN_CERT_FILE=origin.crt CLOUDFLARE_ORIGIN_KEY_FILE=origin.key configure_origin_cert dam.example.org >/dev/null 2>&1
         [ -n "$CLOUDFLARE_ORIGIN_KEY" ] && echo read) )"
if [ "$out" = read ]; then pass "relative file names are read from the caller's folder"; else fail "relative file names are read from the caller's folder" "$out"; fi

out="$( (INTERACTIVE=false; CLOUDFLARE_ORIGIN_CERT=""; CLOUDFLARE_ORIGIN_KEY=""
         configure_origin_cert dam.example.org) 2>&1 )" && status=0 || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$out" | grep -q -- "--origin-cert FILE --origin-key FILE"; then
    pass "unattended: stops without the files"
else
    fail "unattended: stops without the files" "exit=$status $out"
fi

out="$( (INTERACTIVE=false; ORIGIN_CERT_OPT="$WORK/origin.crt"; ORIGIN_KEY_OPT="$WORK/other.key"
         configure_origin_cert dam.example.org) 2>&1 )" && status=0 || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$out" | grep -q "doesn't belong"; then
    pass "unattended: stops on a key that doesn't match"
else
    fail "unattended: stops on a key that doesn't match" "exit=$status $out"
fi

# Interactive: the certificate and key are pasted in. Text around them, Windows line
# endings and the terminal's paste markers are dropped.
pasted() {  # pasted CERT KEY — what someone pastes, as the installer reads it
    printf 'oops, not this\n'
    printf '\033[200~'; sed 's/$/\r/' "$1"; printf '\033[201~\n'
    printf '  '; cat "$2"
}
out="$( (INTERACTIVE=true; CLOUDFLARE_ORIGIN_CERT=""; CLOUDFLARE_ORIGIN_KEY=""
         configure_origin_cert dam.example.org >/dev/null 2>&1
         printf '%s' "$CLOUDFLARE_ORIGIN_CERT" | openssl base64 -d -A | cmp -s - "$WORK/origin.crt" &&
         printf '%s' "$CLOUDFLARE_ORIGIN_KEY" | openssl base64 -d -A | cmp -s - "$WORK/origin.key" && echo same
       ) < <(pasted "$WORK/origin.crt" "$WORK/origin.key") )"
if [ "$out" = same ]; then pass "interactive: a pasted certificate and key are kept"; else fail "interactive: a pasted certificate and key are kept" "$out"; fi

# A wrong key is refused with the reason, and pasting again fixes it.
out="$( (INTERACTIVE=true; CLOUDFLARE_ORIGIN_CERT=""; CLOUDFLARE_ORIGIN_KEY=""
         configure_origin_cert dam.example.org 2>&1 >/dev/null
         printf '%s' "$CLOUDFLARE_ORIGIN_KEY" | openssl base64 -d -A | cmp -s - "$WORK/origin.key" && echo kept
       ) < <(pasted "$WORK/origin.crt" "$WORK/other.key"; echo y; pasted "$WORK/origin.crt" "$WORK/origin.key") )"
if printf '%s' "$out" | grep -q "doesn't belong" && printf '%s' "$out" | grep -q kept; then
    pass "interactive: a wrong key is refused, then pasted again"
else
    fail "interactive: a wrong key is refused, then pasted again" "$out"
fi

# Declining to paste again stops without saving anything.
out="$( (INTERACTIVE=true; CLOUDFLARE_ORIGIN_CERT=""; CLOUDFLARE_ORIGIN_KEY=""
         configure_origin_cert dam.example.org) 2>&1 < <(pasted "$WORK/self.crt" "$WORK/self.key"; echo n) )" && status=0 || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$out" | grep -q "Nothing saved"; then
    pass "interactive: declining to paste again stops"
else
    fail "interactive: declining to paste again stops" "exit=$status $out"
fi

# Files given as options are still read in an interactive install, without pasting.
out="$( (INTERACTIVE=true; ORIGIN_CERT_OPT="$WORK/origin.crt"; ORIGIN_KEY_OPT="$WORK/origin.key"
         configure_origin_cert dam.example.org >/dev/null 2>&1 && [ -n "$CLOUDFLARE_ORIGIN_KEY" ] && echo read) < /dev/null )"
if [ "$out" = read ]; then pass "interactive: --origin-cert/--origin-key skip the paste"; else fail "interactive: --origin-cert/--origin-key skip the paste" "$out"; fi

# Leaving Cloudflare mode clears the certificate, the key and the drop address.
drop_site_test() {  # drop_site_test NAME CADDY_TLS EXPECTED
    CADDY_TLS="$2"; DROP_ADDRESS=drop.example.org
    derive_settings
    if [ "$DROP_SITE" = "$3" ]; then pass "$1"; else fail "$1" "DROP_SITE=$DROP_SITE"; fi
}
drop_site_test "the drop site is on behind Cloudflare with an address" cloudflare on
drop_site_test "the drop site is off without Cloudflare" auto off

echo ""
if [ "$failures" -eq 0 ]; then echo "All Cloudflare certificate tests passed."; else echo "$failures failed."; exit 1; fi
