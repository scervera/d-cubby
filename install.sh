#!/usr/bin/env bash
# D-cubby installer. Writes .env (the only place infrastructure settings and secrets live),
# tests each integration live, and starts the stack with Docker Compose.
#
#   ./install.sh                     interactive first install
#   ./install.sh --reconfigure       change settings (current values are the defaults)
#   ./install.sh --reconfigure --specify
#                                    pick one group of settings from a list (the address,
#                                    email, backups…) and change only that
#   ./install.sh --watchers          only attach (or detach) folders for watched folders,
#                                    then restart D-cubby so it can see them
#   ./install.sh --check             live-test storage, email, AI and face detection
#   ./install.sh --non-interactive   install from environment variables (see below)
#   ./install.sh --upgrade           run this bundle's version, keeping every setting
#   ./install.sh --license KEY       switch to the Licensed Edition (business use, desktop
#                                    sync for the D-cubby Mac app): downloads the licensed
#                                    image (works with an install or --upgrade)
#   ./install.sh --remove-license    go back to the Community Edition
#   ./install.sh --backups           set up backups: a folder on this server and the backup
#                                    passphrase (asks; restarts D-cubby)
#   ./install.sh --backup-offsite    set up (or change) the off-site copy of each backup:
#                                    an S3-compatible bucket (asks; restarts D-cubby)
#   ./install.sh --backup            make a backup now
#   ./install.sh --list-backups      list the backups (--from DIR: another backup folder;
#                                    --offsite: the backups in the off-site bucket)
#   ./install.sh --restore           put a backup back (the newest, or --backup-id ID; asks
#                                    first). --from DIR: a backup folder other than this
#                                    server's. --offsite: download it from the off-site
#                                    bucket first (into the backup folder, or --from DIR).
#                                    --with-settings: restore the settings saved in the
#                                    backup too (asks for the backup passphrase).
#                                    --migrate-storage: move the library into this server's
#                                    storage (its disk, or the bucket it's set up with),
#                                    copying every stored file there from the backup
#   ./install.sh --storage           change where new files are stored (this server's disk or
#                                    an S3-compatible bucket); move the library's files there
#                                    afterwards with --restore --migrate-storage
#   ./install.sh --check-folders     are the folders D-cubby uses there (its files, the
#                                    database, backups, watched folders)? Says which aren't,
#                                    for example on a drive that isn't connected (dcubby start
#                                    and restart ask this first)
#   ./install.sh --status --json     this install as JSON (address, version, edition, storage,
#                                    backups), for programs such as the Mac app
#   ./install.sh --show-backup       one backup (--backup-id ID; --from DIR or --offsite) as
#                                    JSON; with RESTORE_PASSPHRASE, also where its settings keep
#                                    the files. --list-backups --json lists them as JSON
#   ./install.sh --helper on|off     the server helper (Licensed Edition), through which the
#                                    D-cubby Mac app manages backups and restores from any Mac.
#                                    Run through dcubby (dcubby helper on), which keeps it
#                                    running; --no-agent: you run dcubby helper run yourself
#
# Unattended, --backups, --backup-offsite and --storage take their settings from the
# environment, over .env: BACKUP_HOST_PATH and BACKUP_PASSPHRASE; the BACKUP_OFFSITE_* names
# (--backup-offsite --off turns the off-site copy off); STORAGE_PROVIDER, STORAGE_HOST_PATH
# and the S3_* names. --storage also needs --yes.
#
# Exit status: 0 done; 1 failed, nothing changed; 2 the backup passphrase doesn't open the
# backup's settings (--show-backup); 3 a restore stopped after D-cubby was stopped (D-cubby
# stays stopped: fix the problem and run the same restore again).
#
# Most people run these through the dcubby command (dcubby install, dcubby upgrade,
# dcubby license add KEY), which keeps this folder's files up to date.
#
# Options:
#   --version TAG     image tag to run (default: latest, or APP_VERSION from .env)
#   --build           build images from this checkout instead of pulling them
#   --no-start        write .env but don't start the stack
#   --skip-tests      don't run live integration tests
#   --install-docker  first install, on Linux: if Docker is missing, install it without
#                     asking, with Docker's own script (https://get.docker.com), and let
#                     this user run it. Needs root or sudo. Without this option an
#                     interactive install asks, and --non-interactive stops
#   --test-email ADDR address for the SMTP test email (--check / --non-interactive)
#   --test-mobile NUM mobile number for a test text message, with the country code, like
#                     +15551234567 (--check / --non-interactive)
#   --ca-cert FILE    LAN HTTPS: save the root certificate that computers must trust to FILE,
#                     and print its fingerprint
#   --origin-cert FILE, --origin-key FILE
#                     behind Cloudflare's proxy: the Cloudflare Origin Certificate and its
#                     private key (PEM files). With --reconfigure, they replace the current
#                     ones without asking for them
#   --reset           delete this server's D-cubby data (database, uploaded files in the
#                     Docker volume, certificates) and install fresh; asks before deleting
#   --yes             with --reset --non-interactive: delete without asking; with
#                     --remove-license: don't ask; with --restore --non-interactive: restore
#                     (the settings' passphrase then comes from RESTORE_PASSPHRASE)
#   -h, --help
#
# If D-cubby data already exists on this server (from an earlier install, perhaps in another
# folder) and this folder's settings can't open it, the installer stops and offers to reuse
# the earlier .env, reset the database password, or delete the data. It never deletes
# anything without asking, and never touches folders you gave it or S3 buckets.
#
# --non-interactive reads the .env variable names from the environment (see .env.example),
# plus APP_DOMAIN (domain for HTTPS) or APP_HOST (address for plain HTTP; add
# CADDY_TLS=internal for LAN HTTPS). Example:
#   APP_DOMAIN=dam.example.org STORAGE_PROVIDER=local ./install.sh --non-interactive
# Behind Cloudflare's proxy, add CADDY_TLS=cloudflare and the certificate files, and
# DROP_ADDRESS for the drop folder address (or leave it out for none):
#   APP_DOMAIN=dam.example.org CADDY_TLS=cloudflare DROP_ADDRESS=drop.example.org \
#     ./install.sh --non-interactive --origin-cert origin.pem --origin-key origin.key
# Through a Cloudflare Tunnel you already run, add CADDY_TLS=tunnel, and HTTP_PORT
# for the port on 127.0.0.1 that the tunnel sends requests to (80 if left out):
#   APP_DOMAIN=dam.example.org CADDY_TLS=tunnel HTTP_PORT=8080 ./install.sh --non-interactive
# When the tunnel runs on another machine (such as the host of this VM, often with a reverse
# proxy), add TUNNEL_CONNECTOR=remote: D-cubby then answers on this machine's network address.
#
# Requires: bash, openssl, Docker with Compose v2 (on Linux the installer can install Docker). Compatible with macOS bash 3.2.

# Settings are read indirectly (${!key}) when .env is written, so ShellCheck can't see
# their uses:
# shellcheck disable=SC2034

set -Eeo pipefail
# Never exit silently: say where an unexpected failure happened.
trap 'echo -e "\033[0;31m✗ install.sh stopped unexpectedly (line $LINENO). Please report this at https://github.com/scervera/d-cubby/issues\033[0m" >&2' ERR

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Where the command was typed (dcubby passes it on), for file names given relative to it.
CALLER_DIR="${DCUBBY_CALLER_DIR:-$PWD}"
cd "$ROOT"

# caller_path PATH: PATH with ~ expanded, and relative to where the command was typed.
caller_path() {
    local path="${1/#\~/$HOME}"
    case "$path" in /*) printf '%s' "$path" ;; *) printf '%s/%s' "$CALLER_DIR" "$path" ;; esac
}
ENV_FILE="$ROOT/.env"
PENDING_FILE="$ROOT/.env.pending"
OVERRIDE_FILE="$ROOT/docker-compose.override.yml"

if [ -t 1 ]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; BOLD='\033[1m'; DIM='\033[2m'; NC='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; BOLD=''; DIM=''; NC=''
fi
die()  { echo -e "${RED}✗ $*${NC}" >&2; exit "${DIE_STATUS:-1}"; }
warn() { echo -e "${YELLOW}! $*${NC}" >&2; }
info() { echo -e "${BLUE}$*${NC}"; }
ok()   { echo -e "${GREEN}✓ $*${NC}"; }
# cli_hint COMMAND — how to run an installer command: through dcubby, or ./install.sh.
cli_hint() {
    if [ -n "${DCUBBY_CLI:-}" ]; then
        case "$1" in
            backups) echo "dcubby backup setup" ;;
            list-backups) echo "dcubby backup list" ;;
            backup-offsite) echo "dcubby backup offsite" ;;
            *) echo "dcubby $1" ;;
        esac
    elif [ "$1" = install ]; then echo "./install.sh"
    elif [ "$1" = ca-cert ]; then echo "./install.sh --ca-cert d-cubby-root-ca.crt"
    elif [ "$1" = start ]; then echo "docker compose up -d"
    else echo "./install.sh --$1"; fi
}
step() { echo ""; echo -e "${BOLD}── $* ──${NC}"; }

# The installer's version: the release bundle's VERSION, or "dev" in a checkout.
installer_version() {
    if [ -f "$ROOT/VERSION" ]; then tr -d '[:space:]' < "$ROOT/VERSION"; else echo dev; fi
}

# banner [plain] — the D-cubby word art, in an interactive terminal that can show it (UTF-8,
# 70 columns or more); otherwise, or with plain, a one-line title.
banner() {
    local cols locale="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
    cols="$(tput cols 2>/dev/null || echo "${COLUMNS:-80}")"
    case "$locale" in *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) ;; *) cols=0 ;; esac
    if [ "${1:-}" = plain ] || [ "$INTERACTIVE" != true ] || [ ! -t 1 ] || [ "${cols:-0}" -lt 70 ]; then
        echo -e "${BOLD}D-cubby installer${NC} ${DIM}$(installer_version)${NC}"
        return
    fi
    echo ""
    printf '%b' "${BLUE}${BOLD}"
    cat <<'ART'
  ██████╗          ██████╗ ██╗   ██╗ ██████╗  ██████╗  ██╗   ██╗
  ██╔══██╗        ██╔════╝ ██║   ██║ ██╔══██╗ ██╔══██╗ ╚██╗ ██╔╝
  ██║  ██║ █████╗ ██║      ██║   ██║ ██████╔╝ ██████╔╝  ╚████╔╝
  ██║  ██║ ╚════╝ ██║      ██║   ██║ ██╔══██╗ ██╔══██╗   ╚██╔╝
  ██████╔╝        ╚██████╗ ╚██████╔╝ ██████╔╝ ██████╔╝    ██║
  ╚═════╝          ╚═════╝  ╚═════╝  ╚═════╝  ╚═════╝     ╚═╝
ART
    echo -e "${NC}${DIM}$(printf '%64s' "installer $(installer_version)")${NC}"
}

# Public beta notice. Full on a first install (an interactive one then asks to continue;
# --non-interactive and piped runs never ask), short before an upgrade.
beta_notice() {
    echo ""
    if [ "${1:-}" = short ]; then
        echo -e "${YELLOW}${BOLD}D-cubby is a public beta: not for production use.${NC} Make sure you can restore"
        echo -e "${YELLOW}from a backup before upgrading ($(cli_hint list-backups)).${NC}"
        return
    fi
    echo -e "${YELLOW}${BOLD}Public Beta · Not for production use${NC}"
    echo -e "${YELLOW}D-cubby is available for testing and feedback. Do not use it for mission-critical data"
    echo "or as the only copy of any file. Use sample files or copies of existing assets, keep the"
    echo "originals outside D-cubby, and verify that you can restore from a backup before"
    echo -e "upgrading.${NC}"
    echo ""
}

# What each edition is, shown before the choice.
edition_notice() {
    echo "The D-cubby Community Edition is free for noncommercial use under the PolyForm"
    echo "Noncommercial license. The Licensed Edition adds syncing with the D-cubby Mac"
    echo "app and allows business use (but not reselling D-cubby, modified or not, or"
    echo "offering it as a hosted service). Licenses: https://www.d-cubby.com"
}

PROBE_FILE="$ROOT/.env.probe"
# Compose project name, from `name:` in docker-compose.yml. Volumes are named <project>_<volume>.
# COMPOSE_PROJECT_NAME runs a second, separate install (e.g. for testing).
PROJECT="${COMPOSE_PROJECT_NAME:-d-cubby}"

WORK_DIR=""
# DIE_STATUS=3 while a restore has D-cubby stopped: any failure then exits with 3.
DIE_STATUS=1
# shellcheck disable=SC2154  # __status is set in the trap itself
trap '__status=$?; rm -f "$PENDING_FILE" "$PROBE_FILE"; [ -z "$WORK_DIR" ] || rm -rf "$WORK_DIR"; [ -z "${STTY_HIDDEN:-}" ] || stty echo; if [ "$__status" -ne 0 ] && [ "$DIE_STATUS" = 3 ]; then exit 3; fi' EXIT

# ---------------------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------------------
MODE=install; INTERACTIVE=true; BUILD=false; START=true; RUN_TESTS=true; TEST_EMAIL=""; TEST_MOBILE=""; VERSION_OPT=""
SPECIFY=false; CA_FILE_OPT=""; ORIGIN_CERT_OPT=""; ORIGIN_KEY_OPT=""; REMOVE_ORIGIN=false; KEEP_LOCAL_CA=""; RESET=false; ASSUME_YES=false; LICENSE_OPT=""; FROM_OPT=""; BACKUP_ID_OPT=""; WITH_SETTINGS=false; MIGRATE_STORAGE=false; OFFSITE=false; JSON=false; OFFSITE_OFF=false
HELPER_OPT=""; NO_AGENT=false
# Kept when .env is loaded, so OPTIONAL_GEMS=sync ./install.sh --build still means the private build.
SHELL_OPTIONAL_GEMS="${OPTIONAL_GEMS:-}"
INSTALL_DOCKER=false
ORIGINAL_ARGS=("$@")  # for rerun_in_docker_group
while [ $# -gt 0 ]; do
    case "$1" in
        --reconfigure) MODE=reconfigure ;;
        --specify) SPECIFY=true ;;
        --watchers) MODE=watchers ;;
        --check) MODE=check ;;
        --check-folders) MODE=check-folders ;;
        --ca-cert) [ -n "${2:-}" ] || die "--ca-cert needs a file name"; MODE="ca-cert"; CA_FILE_OPT="$(caller_path "$2")"; shift ;;
        --origin-cert) [ -n "${2:-}" ] || die "--origin-cert needs a file"; ORIGIN_CERT_OPT="$(caller_path "$2")"; shift ;;
        --origin-key) [ -n "${2:-}" ] || die "--origin-key needs a file"; ORIGIN_KEY_OPT="$(caller_path "$2")"; shift ;;
        --non-interactive) INTERACTIVE=false ;;
        --version) [ -n "${2:-}" ] || die "--version needs a tag"; VERSION_OPT="$2"; shift ;;
        --build) BUILD=true ;;
        --no-start) START=false ;;
        --skip-tests) RUN_TESTS=false ;;
        --install-docker) INSTALL_DOCKER=true ;;
        --test-email) [ -n "${2:-}" ] || die "--test-email needs an address"; TEST_EMAIL="$2"; shift ;;
        --test-mobile) [ -n "${2:-}" ] || die "--test-mobile needs a number"; TEST_MOBILE="$2"; shift ;;
        --reset) RESET=true ;;
        --yes) ASSUME_YES=true ;;
        --upgrade) MODE=upgrade ;;
        --license) [ -n "${2:-}" ] || die "--license needs a key"; LICENSE_OPT="$2"; shift ;;
        --remove-license) MODE=remove-license ;;
        --backups) MODE=backups ;;
        --backup) MODE=backup ;;
        --backup-offsite) MODE=backup-offsite ;;
        --offsite) OFFSITE=true ;;
        --list-backups) MODE=list-backups ;;
        --restore) MODE=restore ;;
        --from) [ -n "${2:-}" ] || die "--from needs a folder"; FROM_OPT="$(caller_path "$2")"; shift ;;
        --backup-id) [ -n "${2:-}" ] || die "--backup-id needs a backup (see --list-backups)"; BACKUP_ID_OPT="$2"; shift ;;
        --with-settings) WITH_SETTINGS=true ;;
        --migrate-storage) MIGRATE_STORAGE=true ;;
        --storage) MODE=storage ;;
        --status) MODE=status ;;
        --show-backup) MODE=show-backup ;;
        --json) JSON=true ;;
        --off) OFFSITE_OFF=true ;;
        --helper) [ -n "${2:-}" ] || die "--helper needs on or off"; MODE=helper; HELPER_OPT="$2"; shift ;;
        --no-agent) NO_AGENT=true ;;
        -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
    shift
done
[ -t 0 ] || [ "$MODE" = check ] || INTERACTIVE=false
[ "$RESET" = true ] && [ "$MODE" != install ] && die "--reset can't be combined with --reconfigure, --watchers or --check"
[ "$INSTALL_DOCKER" = true ] && [ "$MODE" != install ] && die "--install-docker goes with a first install"
[ "$SPECIFY" = true ] && [ "$MODE" != reconfigure ] && die "--specify goes with --reconfigure"
[ "$SPECIFY" = true ] && [ "$INTERACTIVE" != true ] && die "--specify asks which settings to change: run it in a terminal."
# --license with an existing install (and no other mode) only adds the license.
[ -n "$LICENSE_OPT" ] && [ "$MODE" = install ] && [ -f "$ENV_FILE" ] && MODE=license
# Upgrading and adding a license keep every setting, so they ask nothing.
case "$MODE" in upgrade|license|backup|list-backups|ca-cert|status|show-backup|check-folders) INTERACTIVE=false ;; esac
case "$MODE" in list-backups|restore|show-backup) ;; *) [ "$OFFSITE" = true ] && die "--offsite goes with --list-backups, --show-backup or --restore" ;; esac
[ "$MIGRATE_STORAGE" = true ] && [ "$MODE" != restore ] && die "--migrate-storage goes with --restore"
case "$MODE" in status|list-backups|show-backup) ;; *) [ "$JSON" = true ] && die "--json goes with --status, --list-backups or --show-backup" ;; esac
[ "$MODE" = status ] && [ "$JSON" != true ] && die "--status needs --json (for people: dcubby status)"
[ "$MODE" = show-backup ] && [ "$JSON" != true ] && die "--show-backup needs --json"
[ "$OFFSITE_OFF" = true ] && [ "$MODE" != backup-offsite ] && die "--off goes with --backup-offsite"
[ "$NO_AGENT" = true ] && [ "$HELPER_OPT" != on ] && die "--no-agent goes with --helper on"
case "$MODE" in helper) INTERACTIVE=false ;; esac

# Settings that --backups, --backup-offsite and --storage take from the environment when
# unattended (see take_env_settings). Remembered now, before .env is read over them.
ENV_INPUT_KEYS="BACKUP_HOST_PATH BACKUP_PASSPHRASE BACKUP_OFFSITE_ENDPOINT BACKUP_OFFSITE_REGION BACKUP_OFFSITE_BUCKET
BACKUP_OFFSITE_PREFIX BACKUP_OFFSITE_ACCESS_KEY_ID BACKUP_OFFSITE_SECRET_ACCESS_KEY BACKUP_OFFSITE_FORCE_PATH_STYLE
STORAGE_PROVIDER STORAGE_HOST_PATH S3_ENDPOINT S3_REGION S3_BUCKET S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY
S3_FORCE_PATH_STYLE S3_PUBLIC_ENDPOINT S3_DIRECT_UPLOADS"
for __key in $ENV_INPUT_KEYS; do
    if [ "${!__key+set}" = set ]; then printf -v "__env_$__key" '%s' "${!__key}"; printf -v "__envset_$__key" '%s' 1; fi
done

# ---------------------------------------------------------------------------------------
# Settings storage: every setting is a shell variable named like its .env key.
# ---------------------------------------------------------------------------------------
KEYS="APP_VERSION APP_URL CADDY_SITE_ADDRESS CADDY_TLS CADDY_LOCAL_CA CADDY_LOCAL_CA_FINGERPRINT CADDY_EXTRA_NAMES
CADDY_DEFAULT_SNI RAILS_DISABLE_SSL HTTP_PORT HTTPS_PORT BONJOUR BONJOUR_NAME BONJOUR_INSTANCE COMPOSE_PROFILES SERVER_HELPER
CLOUDFLARE_ORIGIN_CERT CLOUDFLARE_ORIGIN_KEY DROP_ADDRESS DROP_SITE TUNNEL_CONNECTOR
SECRET_KEY_BASE JWT_SECRET_KEY POSTGRES_PASSWORD SETUP_TOKEN
STORAGE_PROVIDER STORAGE_HOST_PATH S3_ENDPOINT S3_REGION S3_BUCKET S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY S3_FORCE_PATH_STYLE
S3_PUBLIC_ENDPOINT S3_DIRECT_UPLOADS
MAX_UPLOAD_SIZE_GB DAM_MAX_FILE_SIZE_GB WATCHED_MOUNTS WATCHED_FOLDER_KEEP_ORIGINALS
BACKUP_HOST_PATH BACKUP_PASSPHRASE
BACKUP_OFFSITE_ENDPOINT BACKUP_OFFSITE_REGION BACKUP_OFFSITE_BUCKET BACKUP_OFFSITE_PREFIX
BACKUP_OFFSITE_ACCESS_KEY_ID BACKUP_OFFSITE_SECRET_ACCESS_KEY BACKUP_OFFSITE_FORCE_PATH_STYLE
SMTP_HOST SMTP_PORT SMTP_USERNAME SMTP_PASSWORD SMTP_TLS SMTP_FROM
SMS_PROVIDER SMS_FROM SMS_ACCOUNT_ID SMS_API_KEY SMS_API_SECRET SMS_COUNTRY_CODES
DAM_AI_PROVIDER DAM_AI_API_KEY DAM_AI_MODEL DAM_AI_BASE_URL
DAM_FACE_DETECTION_ENABLED AWS_REGION AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
DAM_SYNC_LICENSE OPTIONAL_GEMS EVENTS_ENABLED EVENT_CONTACT_RETENTION_DAYS EVENT_MIN_FREE_GB EVENT_CODES_PER_DAY
WEB_CONCURRENCY RAILS_MAX_THREADS JOB_CONCURRENCY"
SECRET_KEYS=" CADDY_LOCAL_CA CLOUDFLARE_ORIGIN_KEY SECRET_KEY_BASE JWT_SECRET_KEY POSTGRES_PASSWORD SETUP_TOKEN S3_SECRET_ACCESS_KEY SMTP_PASSWORD SMS_API_SECRET DAM_AI_API_KEY AWS_SECRET_ACCESS_KEY DAM_SYNC_LICENSE BACKUP_PASSPHRASE BACKUP_OFFSITE_SECRET_ACCESS_KEY "

is_secret() { case "$SECRET_KEYS" in *" $1 "*) return 0 ;; esac; return 1; }

# Read KEY=VALUE lines without executing anything; strips matching single/double quotes.
load_env_file() {
    local file="$1" line key value
    [ -f "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in ''|'#'*) continue ;; esac
        key="${line%%=*}"; value="${line#*=}"
        case "$key" in *[!A-Z0-9_]*|'') continue ;; esac
        value="${value%%[[:space:]]#*}"   # trailing comment (only after whitespace)
        value="$(printf '%s' "$value" | sed -e 's/[[:space:]]*$//')"
        case "$value" in
            \'*\') value="${value#\'}"; value="${value%\'}" ;;
            \"*\") value="${value#\"}"; value="${value%\"}" ;;
        esac
        printf -v "$key" '%s' "$value"
    done < "$file"
}

is_macos() { [ "$(uname -s)" = Darwin ]; }

# Settings that follow from others; worked out whenever .env is written.
derive_settings() {
    # The LAN HTTPS root's fingerprint, for the /trust page and the Bonjour announcement.
    CADDY_LOCAL_CA_FINGERPRINT=""
    if [ "${CADDY_TLS:-}" = internal ] && [ -n "${CADDY_LOCAL_CA:-}" ]; then
        CADDY_LOCAL_CA_FINGERPRINT="$(printf '%s' "$CADDY_LOCAL_CA" | openssl base64 -d -A 2>/dev/null |
            tar -xzOf - root.crt 2>/dev/null | ca_fingerprint 2>/dev/null || true)"
    fi
    # The bonjour service needs the host's own network, which only Linux gives a container.
    # On a Mac, a LaunchAgent announces instead (bonjour_agent).
    COMPOSE_PROFILES=""
    if [ "${BONJOUR:-}" = on ] && ! is_macos; then COMPOSE_PROFILES=bonjour; fi
    # Caddy adds the drop folder site only behind Cloudflare, and only with an address.
    DROP_SITE=off
    if [ "${CADDY_TLS:-}" = cloudflare ] && [ -n "${DROP_ADDRESS:-}" ]; then DROP_SITE=on; fi
    # Where the tunnel runs matters only through a tunnel.
    [ "${CADDY_TLS:-}" = tunnel ] || TUNNEL_CONNECTOR=""
}

write_env_file() {
    local file="$1" key value tmp
    derive_settings
    tmp="$(mktemp "${file}.XXXXXX")"
    chmod 600 "$tmp"
    {
        echo "# D-cubby settings, written by install.sh on $(date -u '+%Y-%m-%d %H:%M UTC')."
        echo "# Change them with ./install.sh --reconfigure. Keep this file private (it holds secrets)."
        for key in $KEYS; do
            value="${!key:-}"
            case "$value" in *"'"*) die "$key contains a single quote ('), which .env can't hold" ;; esac
            printf "%s='%s'\n" "$key" "$value"
        done
    } > "$tmp"
    mv "$tmp" "$file"
}

mask() {
    local v="$1"
    if [ -z "$v" ]; then echo "(empty)"; elif [ ${#v} -le 8 ]; then echo "********"; else echo "${v:0:4}…${v: -2} (${#v} chars)"; fi
}

# ---------------------------------------------------------------------------------------
# Prompts
# ---------------------------------------------------------------------------------------
# ask VAR "Question" [default]  — keeps the current value as the default.
ask() {
    local var="$1" question="$2" def="${3:-${!1:-}}" answer
    if [ "$INTERACTIVE" != true ]; then printf -v "$var" '%s' "$def"; return; fi
    read -r -p "$(echo -e "${BOLD}${question}${NC}${def:+ ${DIM}[$def]${NC}}: ")" answer
    printf -v "$var" '%s' "${answer:-$def}"
}

# ask_secret VAR "Question" — Enter keeps the current value.
ask_secret() {
    local var="$1" question="$2" current="${!1:-}" answer
    [ "$INTERACTIVE" = true ] || return 0
    read -r -s -p "$(echo -e "${BOLD}${question}${NC}${current:+ ${DIM}[keep $(mask "$current")]${NC}}: ")" answer
    echo ""
    [ -n "$answer" ] && printf -v "$var" '%s' "$answer"
    return 0
}

# choose VAR "Question" option1 option2 ... — numbered menu; default is the current value.
choose() {
    local var="$1" question="$2"; shift 2
    local current="${!var:-$1}" i=1 opt answer def_index=1
    if [ "$INTERACTIVE" != true ]; then printf -v "$var" '%s' "$current"; return; fi
    echo -e "${BOLD}${question}${NC}"
    for opt in "$@"; do
        [ "${opt%%|*}" = "$current" ] && def_index=$i
        echo "  $i) ${opt#*|}"
        i=$((i + 1))
    done
    while true; do
        read -r -p "Choose [${def_index}]: " answer
        answer="${answer:-$def_index}"
        case "$answer" in *[!0-9]*|'') echo "Enter a number." ; continue ;; esac
        if [ "$answer" -ge 1 ] && [ "$answer" -lt "$i" ]; then
            eval "opt=\${$answer}"
            printf -v "$var" '%s' "${opt%%|*}"
            return
        fi
        echo "Enter a number between 1 and $((i - 1))."
    done
}

yes_no() {  # yes_no "Question" default(y|n)
    local answer def="${2:-n}"
    [ "$INTERACTIVE" = true ] || { [ "$def" = y ]; return; }
    read -r -p "$(echo -e "${BOLD}$1${NC} [$( [ "$def" = y ] && echo Y/n || echo y/N )]: ")" answer
    answer="${answer:-$def}"
    case "$answer" in [Yy]*) return 0 ;; *) return 1 ;; esac
}

# ---------------------------------------------------------------------------------------
# Folder picker
# ---------------------------------------------------------------------------------------
# An example path that fits this server, for prompts.
example_folder() {
    if [ "$(uname -s)" = Darwin ]; then echo "$HOME/$1"; else echo "/srv/$1"; fi
}

# human_kb KB — a short size like "120 GB".
human_kb() {
    awk -v k="$1" 'BEGIN { split("KB MB GB TB PB", u, " "); i = 1
        while (k >= 1024 && i < 5) { k /= 1024; i++ }
        if (k < 10 && i > 1) printf "%.1f %s", k, u[i]; else printf "%d %s", k, u[i] }'
}

# free_space DIR — free space on DIR's disk, or nothing if df can't tell.
free_space() {
    local kb
    kb="$(df -Pk "$1" 2>/dev/null | awk 'NR == 2 { print $4 }')" || return 0
    case "$kb" in ''|*[!0-9]*) return 0 ;; esac
    human_kb "$kb"
}

# list_disks — one place per line to start looking for a folder: the home folder (unless
# root's), then mounted disks. macOS: /Volumes (the startup disk there is a link to /).
# Linux: real file systems, without system mounts.
list_disks() {
    local d
    if [ "$(id -u)" != 0 ] && [ -d "${HOME:-}" ]; then echo "$HOME"; fi
    if [ "$(uname -s)" = Darwin ]; then
        echo /
        for d in /Volumes/*; do
            if [ -d "$d" ] && [ ! -L "$d" ]; then echo "$d"; fi
        done
    else
        { df -P -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs 2>/dev/null || df -P 2>/dev/null || true; } |
            awk 'NR > 1 { $1 = $2 = $3 = $4 = $5 = ""; sub(/^ +/, ""); print }' |
            while IFS= read -r d; do
                case "$d" in
                    /boot|/boot/*|/snap/*|/run|/run/*|/dev|/dev/*|/sys|/sys/*|/proc|/proc/*|/var/lib/docker*|/etc/*) ;;
                    *) if [ -d "$d" ]; then echo "$d"; fi ;;
                esac
            done
    fi
}

# top_folders DIR — DIR's visible subfolders, at most 25 (Type a path covers the rest).
top_folders() {
    local d n=0
    for d in "${1%/}"/*/; do
        [ -d "$d" ] || continue
        n=$((n + 1))
        [ "$n" -le 25 ] || break
        echo "${d%/}"
    done
}

# The account that must own the folder of uploads: on Linux the app's uid inside the
# container (1000); Docker Desktop and OrbStack on macOS map files to the signed-in user.
storage_folder_owner() {
    if [ "$(uname -s)" = Darwin ]; then id -un; else echo 1000:1000; fi
}

# The account that should own a new watched folder. The app only reads it, so the person
# who drops files into it; but drop folders (keep-originals off) on Linux need the app's uid,
# which removes files once they're imported.
watched_folder_owner() {
    if [ "$(uname -s)" != Darwin ] && [ "${WATCHED_FOLDER_KEEP_ORIGINALS:-true}" = false ]; then
        echo 1000:1000
    else
        id -un
    fi
}

# overlap_reason PATH FILES — why PATH can't be a watched folder when D-cubby keeps its
# own files in FILES (it would import them), or nothing when PATH is clear of FILES.
overlap_reason() {
    local a="${1%/}/" b="${2%/}/"
    if [ "$a" = "$b" ]; then
        echo "That's where D-cubby keeps its own files."
    elif [ "${a#"$b"}" != "$a" ]; then
        echo "It's inside $2, where D-cubby keeps its own files."
    elif [ "${b#"$a"}" != "$b" ]; then
        echo "It contains $2, where D-cubby keeps its own files, so D-cubby would import them."
    fi
}

# create_with_sudo PATH OWNER — after a plain mkdir of PATH failed (e.g. on a disk owned by
# root): offers to create it with sudo and hand it to OWNER. Otherwise prints the commands
# to do so and fails, so the caller asks again.
create_with_sudo() {
    local path="$1" owner="$2"
    if [ "$(id -u)" = 0 ]; then
        warn "Create it yourself, or choose another place."
        return 1
    fi
    if [ "$INTERACTIVE" = true ] && command -v sudo >/dev/null 2>&1 &&
        yes_no "Create it with sudo? (asks for your login password)" y; then
        if sudo mkdir -p "$path" && sudo chown "$owner" "$path"; then
            return 0
        fi
        warn "sudo couldn't create it."
    fi
    warn "To create it yourself, run this in another window, then choose it here:"
    warn "  sudo mkdir -p '$path' && sudo chown $owner '$path'"
    return 1
}

# pick_folder VAR "Question" create|existing NEW_NAME OWNER [AVOID] — asks for a folder on
# this server: choose a disk, then a folder at its top (or, with create, a new folder there,
# suggested as NEW_NAME and handed to OWNER if it takes sudo), or type a path. AVOID is a
# folder that the answer may not be, be inside or contain (D-cubby's own files); it isn't
# listed. A bad answer asks again rather than stopping. Sets VAR to an absolute path; VAR
# mustn't be the name of one of the locals below, which would keep the answer in here.
pick_folder() {
    local var="$1" question="$2" mode="$3" new_name="$4" owner="$5" avoid="${6:-}" current="${!1:-}"
    local example line base pick path name free err
    local -a disks=() options=()
    example="$(example_folder "$new_name")"
    while IFS= read -r line; do
        if [ -n "$line" ]; then disks+=("$line"); fi
    done < <(list_disks)
    while true; do
        options=()
        if [ -n "$current" ]; then options+=("keep|Keep the current folder: $current"); fi
        for line in "${disks[@]}"; do
            free="$(free_space "$line")"
            if [ "$line" = "${HOME:-}" ]; then
                options+=("$line|$line (your home folder)${free:+ — $free free}")
            else
                options+=("$line|$line${free:+ — $free free}")
            fi
        done
        options+=("type|Type a path")
        base=""
        choose base "$question" "${options[@]}"
        if [ "$base" = keep ]; then
            path="$current"
        elif [ "$base" = type ]; then
            ask path "Folder (full path, e.g. $example)" ""
        else
            options=("$base|This folder: $base")
            while IFS= read -r line; do
                if [ "$line" != "$avoid" ]; then options+=("$line|${line##*/}/"); fi
            done < <(top_folders "$base")
            if [ "$mode" = create ]; then options+=("new|Create a new folder in $base"); fi
            options+=("type|Type a path" "back|Back to the list of disks")
            pick=""
            choose pick "Which folder in $base?" "${options[@]}"
            case "$pick" in
                back) continue ;;
                type) ask path "Folder (full path, e.g. $example)" "" ;;
                new)
                    name=""
                    ask name "Name of the new folder" "$new_name"
                    case "$name" in
                        ''|.|..|*/*) warn "Use a plain folder name, like $new_name."; continue ;;
                    esac
                    path="${base%/}/$name"
                    ;;
                *) path="$pick" ;;
            esac
        fi
        case "$path" in \~) path="$HOME" ;; \~/*) path="$HOME/${path#\~/}" ;; esac
        case "$path" in
            '') continue ;;
            /*) ;;
            *) warn "Use a full path starting with /, for example $example"; continue ;;
        esac
        [ "$path" = / ] || path="${path%/}"
        case "$path" in
            *,*|*"'"*|*'"'*|*'|'*) warn "D-cubby can't use a folder whose path has a comma, quote or |. Choose another."; continue ;;
        esac
        if [ -n "$avoid" ] && [ -n "$(overlap_reason "$path" "$avoid")" ]; then
            warn "Can't use $path: $(overlap_reason "$path" "$avoid") Choose another folder."
            continue
        fi
        if [ "$mode" = existing ]; then
            [ -d "$path" ] || { warn "$path isn't a folder on this server."; continue; }
        elif [ ! -d "$path" ]; then
            yes_no "$path doesn't exist yet. Create it?" y || continue
            # mkdir says why it failed, e.g. "Permission denied" on a disk owned by root.
            # (|| true: a failure here is expected, and mustn't set off the ERR trap.)
            err="$(mkdir -p "$path" 2>&1 || true)"
            if [ ! -d "$path" ]; then
                warn "Couldn't create $path: ${err##*: }"
                create_with_sudo "$path" "$owner" || continue
            fi
            ok "Created $path"
        fi
        printf -v "$var" '%s' "$path"
        return 0
    done
}

# ---------------------------------------------------------------------------------------
# Docker helpers
# ---------------------------------------------------------------------------------------
compose_files() {
    local files="-f docker-compose.yml"
    [ -f "$OVERRIDE_FILE" ] && files="$files -f docker-compose.override.yml"
    [ "$BUILD" = true ] && files="$files -f docker-compose.build.yml"
    echo "$files"
}

# dc ENV_FILE args... — docker compose with a given settings file.
dc() {
    local env_file="$1"; shift
    # shellcheck disable=SC2046
    D_CUBBY_ENV_FILE="$env_file" docker compose --env-file "$env_file" $(compose_files) "$@"
}

# The registry sign-ins Docker has saved for this user. Docker sends a saved sign-in with every
# download, even of a public image, and the registry refuses the download when the sign-in is
# wrong or expired ("denied", "incorrect username or password"). D-cubby's images and the
# ones it uses (Caddy, PostgreSQL) are public: they need no sign-in at all.
saved_registry_logins() {
    local config="${DOCKER_CONFIG:-$HOME/.docker}/config.json"
    [ -f "$config" ] || return 0
    grep -q '"ghcr.io"' "$config" && echo ghcr.io
    grep -Eq '"(https://)?(index\.)?docker\.io(/v1/?)?"' "$config" && echo "Docker Hub"
    return 0
}

# Printed when a download or build fails: says which saved sign-ins to remove, if any.
registry_login_hint() {
    local logins registry
    logins="$(saved_registry_logins)"
    if [ -z "$logins" ]; then
        warn "The usual causes: no internet connection, or a version that doesn't exist (see"
        warn "https://github.com/scervera/d-cubby/releases)."
        return 0
    fi
    warn "Docker has saved sign-ins for: $(echo "$logins" | paste -sd, - | sed 's/,/, /g')."
    warn "D-cubby's images are public and need no sign-in, but Docker sends a saved one anyway,"
    warn "and the registry refuses the download when it's wrong or expired (\"denied\" or"
    warn "\"incorrect username or password\" above). Sign out, then run this again:"
    while IFS= read -r registry; do
        case "$registry" in
            ghcr.io) warn "    docker logout ghcr.io" ;;
            *)       warn "    docker logout" ;;
        esac
    done <<< "$logins"
}

# pull_services EXCLUDED... — the services to download: all of them (the override and
# profiles can add some) except the ones named, which are built or loaded here instead.
pull_services() {
    local svc out=""
    for svc in $(dc "$PENDING_FILE" config --services); do
        case " $* " in *" $svc "*) ;; *) out="$out $svc" ;; esac
    done
    echo "$out"
}

images_ready=false
prepare_images() {
    [ "$images_ready" = true ] && return
    write_env_file "$PENDING_FILE"
    local skip="" pull
    if [ "$BUILD" = true ]; then
        info "Building images from this checkout (first build takes a few minutes)…"
        if ! dc "$PENDING_FILE" build api web dav; then
            registry_login_hint
            die "couldn't build the images (see Docker's messages above)"
        fi
        skip="api worker web dav bonjour"
    elif is_private; then
        WORK_DIR="${WORK_DIR:-$(mktemp -d)}"  # made here, so the EXIT trap removes it
        # In a subshell, so a refused key or failed download can be answered (see
        # licensed_image_failed) rather than ending the installer.
        until ( fetch_private_image ); do
            licensed_image_failed || break
        done
        write_env_file "$PENDING_FILE"  # the edition or key may have changed
        if is_private; then skip="api worker"; fi
    fi
    # Every image is downloaded here, not left to 'docker compose up', so a failed download
    # stops with a reason rather than partway through starting.
    # shellcheck disable=SC2086  # skip is a list of service names
    pull="$(pull_services $skip)"
    info "Downloading D-cubby ${APP_VERSION} images…"
    # shellcheck disable=SC2086
    if ! dc "$PENDING_FILE" pull --quiet $pull; then
        local image missing=false
        for image in $(dc "$PENDING_FILE" config --images); do
            docker image inspect "$image" >/dev/null 2>&1 || missing=true
        done
        registry_login_hint
        [ "$missing" = false ] || die "couldn't download the images (see Docker's messages above)"
        warn "Couldn't download ${APP_VERSION}; using the copies already on this server."
    fi
    images_ready=true
}

# ---------------------------------------------------------------------------------------
# The licensed (private) API image, with desktop sync for the D-cubby Mac app. It isn't in
# any registry: the license key downloads it from the D-cubby website.
# ---------------------------------------------------------------------------------------
PRIVATE_IMAGE=ghcr.io/scervera/d-cubby-api-sync
# Where licensed images come from. D_CUBBY_IMAGE_SOURCE=/path/to/image.tar.gz (with a
# .sha256 file next to it) uses a local file instead, for testing.
DOWNLOAD_URL="${D_CUBBY_DOWNLOAD_URL:-https://www.d-cubby.com/download/api}"

is_private() { [ "${OPTIONAL_GEMS:-}" = sync ]; }
api_image() { if is_private; then echo "$PRIVATE_IMAGE:$APP_VERSION"; else echo "ghcr.io/scervera/d-cubby-api:$APP_VERSION"; fi; }

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
    else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# Licensed images exist for releases only. A release's own installer knows its version; one from
# a checkout or a branch download runs 'latest' unless --version names a release.
licensed_version_ok() { [ "$BUILD" = true ] || case "$APP_VERSION" in latest|'') return 1 ;; esac; }
LICENSED_VERSION_HELP="The Licensed Edition needs a release version, and this installer doesn't have one. Add --version with a release from https://github.com/scervera/d-cubby/releases, for example: --version 0.10.0"

fetch_private_image() {
    local image arch file expected
    image="$(api_image)"
    [ -n "${DAM_SYNC_LICENSE:-}" ] || die "Desktop sync needs a license key: ./install.sh --license KEY"
    licensed_version_ok || die "$LICENSED_VERSION_HELP"
    if docker image inspect "$image" >/dev/null 2>&1; then
        ok "The licensed image for ${APP_VERSION} is already on this server."
        return 0
    fi
    WORK_DIR="${WORK_DIR:-$(mktemp -d)}"
    file="$WORK_DIR/api-image.tar.gz"
    if [ -n "${D_CUBBY_IMAGE_SOURCE:-}" ]; then
        info "Using the licensed image from ${D_CUBBY_IMAGE_SOURCE}…"
        cp "$D_CUBBY_IMAGE_SOURCE" "$file"
        expected="$(cut -d' ' -f1 < "${D_CUBBY_IMAGE_SOURCE}.sha256")"
    else
        arch="$(docker version --format '{{.Server.Arch}}' 2>/dev/null || true)"
        case "$arch" in amd64|arm64) ;; x86_64) arch=amd64 ;; aarch64) arch=arm64 ;;
            *) die "Licensed images are made for amd64 and arm64; this server's Docker reports '${arch:-nothing}'." ;; esac
        info "Downloading the licensed D-cubby ${APP_VERSION} image (${arch})…"
        expected="$(download_private_image "$arch" "$file")" || exit 1
    fi
    [ -n "$expected" ] || die "The download didn't come with a checksum, so it can't be checked."
    [ "$(sha256_of "$file")" = "$expected" ] || die "The downloaded image doesn't match its checksum. Try again."
    docker load --quiet --input "$file" >/dev/null || die "Docker couldn't load the downloaded image."
    docker image inspect "$image" >/dev/null 2>&1 || die "The download didn't contain $image."
    rm -f "$file"
    ok "Licensed image $image loaded."
}

# download_private_image ARCH FILE — prints the expected SHA-256. The key goes in a header
# read from a private file, so it never appears in a URL, a log or the process list.
download_private_image() {
    local arch="$1" file="$2" headers="$WORK_DIR/request-headers" response="$WORK_DIR/response-headers"
    local body="$WORK_DIR/response-body" status location checksum
    ( umask 077; printf 'Authorization: Bearer %s\n' "$DAM_SYNC_LICENSE" > "$headers" )
    status="$(curl -sS -o "$body" -D "$response" -w '%{http_code}' -H "@$headers" \
        "${DOWNLOAD_URL}?version=${APP_VERSION}&arch=${arch}" 2>/dev/null)" || status=000
    rm -f "$headers"
    case "$status" in
        301|302|303|307) ;;
        401) die "The license key was refused: $(reason "$body" "it isn't valid")." ;;
        403) die "The license key was refused: $(reason "$body" "it has expired")." ;;
        404) die "The licensed image for version ${APP_VERSION} (${arch}) isn't available yet. It's published shortly after each release." ;;
        000) die "Couldn't reach ${DOWNLOAD_URL} (check the internet connection)." ;;
        *) die "The download failed (HTTP $status): $(reason "$body" "no reason given")." ;;
    esac
    location="$(header_value Location "$response")"
    checksum="$(header_value X-Checksum-SHA256 "$response")"
    [ -n "$location" ] || die "The download server didn't say where the image is."
    # A redirect to a path on the same site.
    case "$location" in /*) location="$(printf '%s' "$DOWNLOAD_URL" | sed -E 's#^(https?://[^/]+).*#\1#')$location" ;; esac
    curl -fsSL --retry 3 -o "$file" "$location" || die "Downloading the image failed. Try again."
    printf '%s' "$checksum"
}

header_value() {  # header_value NAME FILE — the last value of that response header
    grep -i "^$1:" "$2" | tail -1 | cut -d: -f2- | tr -d '\r' | sed -e 's/^ *//' -e 's/ *$//'
}

reason() {  # reason BODY_FILE FALLBACK — the server's one-line explanation, if it gave one
    local text
    text="$(head -c 300 "$1" 2>/dev/null | tr -d '\r' | head -1)"
    text="${text%.}"  # the caller adds the full stop
    case "$text" in ''|'<'*|'{'*) printf '%s' "$2" ;; *) printf '%s' "$text" ;; esac
}

# run_check NAME [extra docker args] — runs bin/rails d_cubby:check:NAME with pending settings.
run_check() {
    local name="$1"; shift
    write_env_file "$PENDING_FILE"
    prepare_images
    dc "$PENDING_FILE" run --rm --no-deps -T -e RAILS_LOG_LEVEL=warn "$@" api bin/rails "d_cubby:check:$name" 2>&1 | grep -v "^ *Container d-cubby-api-run"
}

# test_until_ok NAME "what to fix" [extra docker args] — in interactive mode, offers retry.
# Returns 1 if the user chose to continue anyway or to change the settings.
test_integration() {
    local name="$1"; shift
    [ "$RUN_TESTS" = true ] || return 0
    info "Testing ${name}…"
    if run_check "$name" "$@"; then
        return 0
    fi
    if [ "$INTERACTIVE" != true ]; then
        die "the $name test failed (rerun with --skip-tests to install anyway)"
    fi
    yes_no "The test failed. Change these settings?" y && return 1
    warn "Continuing with settings that failed the test."
    return 0
}

random_hex() { openssl rand -hex "$1"; }

port_in_use() {
    if command -v ss >/dev/null 2>&1; then ss -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "[:.]$1\$"
    elif command -v lsof >/dev/null 2>&1; then lsof -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1
    else return 1; fi
}

# ---------------------------------------------------------------------------------------
# Sections
# ---------------------------------------------------------------------------------------
DOCKER_DOCS="https://docs.docker.com/engine/install/"

# Docker is missing: on Linux, offers to install it with Docker's own script, which adds
# Docker's package repository and installs Docker Engine with Compose. Only for a first
# install, and never without a yes or --install-docker. An existing Docker is never touched.
install_docker() {
    if is_macos; then die "Docker is not installed. Install and start Docker Desktop or OrbStack, then run this again."; fi
    [ "$MODE" = install ] || die "Docker is not installed. See $DOCKER_DOCS"

    local sudo="" user script
    user="$(id -un)"
    if [ "$(id -u)" != 0 ]; then
        command -v sudo >/dev/null 2>&1 || die "Docker is not installed, and installing it needs root. Run this as root, or see $DOCKER_DOCS"
        sudo=sudo
    fi
    if [ "$INSTALL_DOCKER" != true ]; then
        [ "$INTERACTIVE" = true ] || die "Docker is not installed. Add --install-docker to install it, or see $DOCKER_DOCS"
        echo "Docker is not installed. The installer can install it now, with Docker's official"
        echo "script (https://get.docker.com): it adds Docker's package repository to this server."
        echo "Docker doesn't recommend this script for production servers: it installs the newest"
        echo "version, with few choices. To choose the version yourself, answer no and see"
        echo "$DOCKER_DOCS"
        if [ -n "$sudo" ]; then
            echo "It uses sudo, and adds $user to the docker group so that you can run D-cubby."
            echo "Anyone in that group can control this whole server, as root can."
        fi
        yes_no "Install Docker?" y || die "D-cubby needs Docker. Install it ($DOCKER_DOCS), then run this again."
    fi

    # Downloaded in full before it runs, so a dropped connection can't run half a script.
    WORK_DIR="$(mktemp -d)"
    script="$WORK_DIR/get-docker.sh"
    if command -v curl >/dev/null 2>&1; then curl -fsSL --retry 3 -o "$script" https://get.docker.com || rm -f "$script"
    elif command -v wget >/dev/null 2>&1; then wget -qO "$script" https://get.docker.com || rm -f "$script"
    else die "Downloading Docker needs curl or wget. Install one, or see $DOCKER_DOCS"; fi
    [ -s "$script" ] || die "Couldn't download Docker's install script. Check the internet connection, or see $DOCKER_DOCS"
    info "Installing Docker (this takes a few minutes)…"
    # The script would read these as its own options.
    $sudo env -u VERSION -u CHANNEL sh "$script" ||
        die "Docker's install script failed (see above). Install Docker yourself ($DOCKER_DOCS), then run this again."
    rm -rf "$WORK_DIR"; WORK_DIR=""
    hash -r
    command -v docker >/dev/null 2>&1 || die "Docker still isn't installed. See $DOCKER_DOCS"

    # The script starts Docker where systemd runs; elsewhere, try the service command.
    if ! $sudo docker info >/dev/null 2>&1; then
        $sudo service docker start >/dev/null 2>&1 || true
        local i
        for i in 1 2 3 4 5 6 7 8 9 10; do
            $sudo docker info >/dev/null 2>&1 && break
            [ "$i" = 10 ] || sleep 2
        done
        $sudo docker info >/dev/null 2>&1 || die "Docker is installed but didn't start. Start it, then run this again."
    fi
    ok "Docker is installed."
    if [ -n "$sudo" ] && ! docker info >/dev/null 2>&1; then
        sudo usermod -aG docker "$user" || die "Couldn't add $user to the docker group. Run: sudo usermod -aG docker $user, then log in again and run this again."
        rerun_in_docker_group "$user"
    fi
}

# A new group only counts from the next login, so this starts the installer again with it
# (sg), with the same options. DCUBBY_DOCKER_GROUP skips the questions already answered.
rerun_in_docker_group() {
    local arg command
    ok "$1 can now use Docker. In other terminals, log out and in again first."
    command -v sg >/dev/null 2>&1 || die "Log out and in again, then run this again to continue."
    command="exec bash ./install.sh"
    for arg in ${ORIGINAL_ARGS[@]+"${ORIGINAL_ARGS[@]}"}; do
        command="$command '$(printf '%s' "$arg" | sed "s/'/'\\\\''/g")'"
    done
    DCUBBY_DOCKER_GROUP=1 exec sg docker -c "$command"
}

preflight() {
    step "Checking this server"
    command -v docker >/dev/null 2>&1 || install_docker
    docker info >/dev/null 2>&1 || die "Docker is installed but not running, or this user can't use it (try sudo, or add the user to the docker group)."
    docker compose version >/dev/null 2>&1 || die "Docker Compose v2 is missing (the 'docker compose' command)."
    command -v openssl >/dev/null 2>&1 || die "openssl is required to generate secrets."
    ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null), $(docker compose version --short 2>/dev/null)"

    local free_kb
    free_kb="$(df -Pk "$ROOT" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
    if [ -n "$free_kb" ] && [ "$free_kb" -lt 10485760 ]; then
        warn "Less than 10 GB free on this disk ($((free_kb / 1048576)) GB). Uploaded files need room."
    fi
}

# This server's address on the local network, or nothing. Linux: hostname -I; macOS:
# ipconfig. Either may be missing.
lan_ip() {
    local ip
    ip="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
    [ -n "$ip" ] || ip="$(ipconfig getifaddr en0 2>/dev/null || true)"
    [ -n "$ip" ] || ip="$(ipconfig getifaddr en1 2>/dev/null || true)"
    printf '%s' "$ip"
}

is_ip_address() {
    case "$1" in *:*) return 0 ;; esac  # IPv6
    [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

# Addresses that routers hand out on home and office networks (10/8, 172.16/12, 192.168/16).
is_private_ipv4() {
    case "$1" in
        10.*|192.168.*) return 0 ;;
        172.1[6-9].*|172.2[0-9].*|172.3[01].*) return 0 ;;
    esac
    return 1
}

# Endings that browsers always load over HTTPS (they're on the HSTS preload list as whole
# top-level domains), so a plain-HTTP D-cubby can never be reached under them.
https_only_tld() {
    case "${1##*.}" in
        app|bank|boo|dad|day|dev|esq|foo|ing|insurance|meme|mov|new|page|phd|prof|rsvp|zip)
            return 0 ;;
    esac
    return 1
}

# LAN HTTPS: Caddy's own certificate authority (tls internal) signs a certificate for the
# address people use. Each computer trusts the authority's root once; see ca_cert_hint.
# ---------------------------------------------------------------------------------------
# Bonjour: D-cubby announces itself on the local network, so the Mac app lists it at sign-in
# and a .local name (dcubby.local) finds it whatever IP address the router gives it.
# On Linux the bonjour service does it (docker/dav/bonjour, host network); on a Mac, a
# LaunchAgent running dns-sd under the Mac's own .local name.
# ---------------------------------------------------------------------------------------
# One LaunchAgent per install: a second install on the same Mac (COMPOSE_PROJECT_NAME, e.g.
# a test) gets its own, so it never replaces the first one's announcement.
if [ "$PROJECT" = d-cubby ]; then
    BONJOUR_AGENT_LABEL=org.dcubby.bonjour
else
    BONJOUR_AGENT_LABEL="org.dcubby.bonjour.$(printf '%s' "$PROJECT" | tr -c 'A-Za-z0-9.-' '-')"
fi

# The server helper's folder, LaunchAgent (macOS) and systemd unit (Linux): one per install.
HELPER_DIR="$ROOT/helper"
if [ "$PROJECT" = d-cubby ]; then
    HELPER_AGENT_LABEL=org.dcubby.helper; HELPER_UNIT=dcubby-helper.service
else
    HELPER_AGENT_LABEL="org.dcubby.helper.$(printf '%s' "$PROJECT" | tr -c 'A-Za-z0-9.-' '-')"
    HELPER_UNIT="dcubby-helper-$(printf '%s' "$PROJECT" | tr -c 'A-Za-z0-9.-' '-').service"
fi

# BONJOUR is on or off; true/false, yes/no and 1/0 mean the same. Anything else stops the
# installer rather than guessing.
normalize_bonjour() {
    case "$(printf '%s' "${BONJOUR:-}" | tr '[:upper:]' '[:lower:]')" in
        '') ;;
        on|true|yes|1) BONJOUR=on ;;
        off|false|no|0) BONJOUR=off ;;
        *) die "BONJOUR must be on or off (it is '$BONJOUR')" ;;
    esac
}

# This Mac's own .local name, which macOS announces itself (like studio-mac.local).
mac_local_name() {
    local n
    n="$(scutil --get LocalHostName 2>/dev/null || true)"
    [ -n "$n" ] && printf '%s.local' "$(printf '%s' "$n" | tr '[:upper:]' '[:lower:]')"
}

# This machine's IPv4 addresses, one per line.
this_host_ips() {
    if is_macos; then ifconfig 2>/dev/null | awk '$1 == "inet" {print $2}'
    elif command -v ip >/dev/null 2>&1; then ip -4 -o addr show 2>/dev/null | awk '{split($4, a, "/"); print a[1]}'
    else hostname -I 2>/dev/null | tr ' ' '\n'; fi
}

# The IPv4 addresses a .local NAME answers with on this network. Prints nothing when nothing
# answers, or when this machine can't look .local names up (Linux without avahi or nss-mdns).
resolve_local() {
    if is_macos; then
        dscacheutil -q host -a name "$1" 2>/dev/null | awk '/^ip_address:/ {print $2}'
    elif command -v avahi-resolve >/dev/null 2>&1; then
        avahi-resolve -4 -n "$1" 2>/dev/null | awk '{print $2}'
    elif command -v getent >/dev/null 2>&1; then
        getent ahostsv4 "$1" 2>/dev/null | awk '{print $1}' | sort -u
    fi
}

# True when another device answers for NAME (this server answering doesn't count).
local_name_taken() {
    local ips ip mine
    ips="$(resolve_local "$1" || true)"
    [ -n "$ips" ] || return 1
    mine="$(this_host_ips || true)"
    for ip in $ips; do
        printf '%s\n' "$mine" | grep -qxF "$ip" || return 0
    done
    return 1
}

# dcubby.local, or dcubby-2.local and so on when another device has it.
free_local_name() {
    local n=1 name=dcubby.local
    while local_name_taken "$name" && [ $n -lt 9 ]; do
        n=$((n + 1)); name="dcubby-$n.local"
    done
    printf '%s' "$name"
}

# Asks whether to announce D-cubby on this network; sets BONJOUR (on|off).
ask_bonjour() {
    local def=y
    normalize_bonjour
    [ "${BONJOUR:-}" = off ] && def=n
    echo "D-cubby can announce itself on this network (Bonjour): the Mac app then lists it when"
    echo "you sign in, and a .local name reaches it even after the router changes its IP address."
    if is_macos; then
        echo "On a Mac, it's announced while you're logged in, under this Mac's name ($(mac_local_name))."
    fi
    if yes_no "Announce D-cubby on this network?" "$def"; then BONJOUR=on; else BONJOUR=off; fi
}

# The port in APP_URL, or the scheme's usual one.
app_url_port() {
    local port
    port="$(printf '%s' "${APP_URL:-}" | sed -n 's#^[a-z]*://[^/:]*:\([0-9][0-9]*\).*#\1#p')"
    if [ -z "$port" ]; then case "${APP_URL:-}" in https:*) port=443 ;; *) port=80 ;; esac; fi
    printf '%s' "$port"
}

xml_escape() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

# The LaunchAgent that announces D-cubby from a Mac (dns-sd keeps the announcement up while
# it runs; launchd starts it at login and restarts it).
bonjour_agent_plist() {
    local arg args="" fp
    fp="$(printf '%s' "${CADDY_LOCAL_CA_FINGERPRINT:-}" | tr -d ':' | tr '[:upper:]' '[:lower:]')"
    for arg in /usr/bin/dns-sd -R "${BONJOUR_INSTANCE:-D-cubby}" _dcubby._tcp local "$(app_url_port)" \
        "url=${APP_URL%/}" ${APP_VERSION:+"version=$APP_VERSION"} ${fp:+"ca=$fp"}; do
        args="$args
		<string>$(xml_escape "$arg")</string>"
    done
    cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$BONJOUR_AGENT_LABEL</string>
	<key>ProgramArguments</key>
	<array>$args
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>StandardOutPath</key>
	<string>/dev/null</string>
</dict>
</plist>
PLIST
}

# Brings the announcement in line with the settings: starts, updates or stops it.
apply_bonjour() {
    if is_macos; then bonjour_agent; return 0; fi
    [ "${BONJOUR:-}" = on ] && return 0
    # Compose leaves a service running when its profile is turned off: stop it here.
    local ids
    ids="$(docker ps -aq --filter "label=com.docker.compose.project=$PROJECT" \
        --filter "label=com.docker.compose.service=bonjour" 2>/dev/null || true)"
    if [ -n "$ids" ]; then
        # shellcheck disable=SC2086
        docker rm -f $ids >/dev/null 2>&1 || true
        ok "Stopped announcing D-cubby on the network (Bonjour)."
    fi
}

bonjour_agent() {
    local plist="$HOME/Library/LaunchAgents/$BONJOUR_AGENT_LABEL.plist" domain new
    domain="gui/$(id -u)"
    normalize_bonjour
    if [ "${BONJOUR:-}" != on ]; then
        [ -f "$plist" ] || return 0
        launchctl bootout "$domain/$BONJOUR_AGENT_LABEL" >/dev/null 2>&1 || true
        rm -f "$plist"
        ok "Stopped announcing D-cubby on the network (Bonjour)."
        return 0
    fi
    new="$(bonjour_agent_plist)"
    if [ -f "$plist" ] && [ "$(cat "$plist")" = "$new" ] &&
        launchctl print "$domain/$BONJOUR_AGENT_LABEL" >/dev/null 2>&1; then
        return 0
    fi
    mkdir -p "$(dirname "$plist")"
    launchctl bootout "$domain/$BONJOUR_AGENT_LABEL" >/dev/null 2>&1 || true
    printf '%s\n' "$new" > "$plist"
    if launchctl bootstrap "$domain" "$plist" >/dev/null 2>&1; then
        ok "Announcing D-cubby on this network as $(mac_local_name) (Bonjour)."
    else
        warn "Couldn't start the Bonjour announcement (launchctl refused; are you logged in to this"
        warn "Mac's desktop?). It starts at your next login: $plist"
    fi
}

# Is the announcement running? For --check.
bonjour_running() {
    if is_macos; then launchctl print "gui/$(id -u)/$BONJOUR_AGENT_LABEL" >/dev/null 2>&1; return; fi
    [ -n "$(docker ps -q --filter "label=com.docker.compose.project=$PROJECT" \
        --filter "label=com.docker.compose.service=bonjour" 2>/dev/null || true)" ]
}

# ---------------------------------------------------------------------------------------
# Server helper (Licensed Edition): a small process on this server, outside Docker, that runs
# a few dcubby commands (backups, restores, storage) when the server's owner asks for them in
# the D-cubby Mac app, from any Mac. It opens no network port: the API writes each request
# into the helper folder (mounted into the api container only) and reads the job's status
# and log back from it. SERVER_HELPER: off; on (kept running by a LaunchAgent or a systemd
# unit); manual (on, but you keep `dcubby helper run` running yourself).
# ---------------------------------------------------------------------------------------
helper_on() { case "${SERVER_HELPER:-off}" in on|manual) return 0 ;; esac; return 1; }

# Makes the helper folder before D-cubby starts (Docker would otherwise make it, as root).
# The API runs as uid 1000 in its container and writes the requests.
prepare_helper_dir() {
    mkdir -p "$HELPER_DIR/requests" "$HELPER_DIR/jobs"
    chmod 700 "$HELPER_DIR" "$HELPER_DIR/requests"
    chmod 755 "$HELPER_DIR/jobs"
    if ! is_macos && [ "$(id -u)" != 1000 ]; then
        chown 1000:1000 "$HELPER_DIR" "$HELPER_DIR/requests" "$HELPER_DIR/jobs" 2>/dev/null ||
            warn "Couldn't hand $HELPER_DIR to uid 1000 (the app's account): sudo chown -R 1000:1000 '$HELPER_DIR'"
    fi
    return 0
}

# The PATH the helper runs with: where docker is, then the usual places.
helper_path() {
    local docker_dir=""
    docker_dir="$(dirname "$(command -v docker 2>/dev/null || echo /usr/local/bin/docker)")"
    printf '%s:/usr/local/bin:/opt/homebrew/bin:/Applications/Docker.app/Contents/Resources/bin:/usr/bin:/bin:/usr/sbin:/sbin' "$docker_dir"
}

helper_agent_plist() {
    local arg args=""
    for arg in "$DCUBBY_SELF" --home "$ROOT" helper run; do
        args="$args
		<string>$(xml_escape "$arg")</string>"
    done
    cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$HELPER_AGENT_LABEL</string>
	<key>ProgramArguments</key>
	<array>$args
	</array>
	<key>EnvironmentVariables</key>
	<dict>
		<key>PATH</key>
		<string>$(xml_escape "$(helper_path)")</string>
	</dict>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ThrottleInterval</key>
	<integer>10</integer>
	<key>StandardOutPath</key>
	<string>$(xml_escape "$HELPER_DIR/helper.log")</string>
	<key>StandardErrorPath</key>
	<string>$(xml_escape "$HELPER_DIR/helper.log")</string>
</dict>
</plist>
PLIST
}

# macOS: a LaunchAgent, so the helper runs while you're logged in (as Docker Desktop does).
helper_agent_mac() {
    local plist="$HOME/Library/LaunchAgents/$HELPER_AGENT_LABEL.plist" domain new
    domain="gui/$(id -u)"
    if [ "${SERVER_HELPER:-off}" != on ]; then
        [ -f "$plist" ] || return 0
        launchctl bootout "$domain/$HELPER_AGENT_LABEL" >/dev/null 2>&1 || true
        rm -f "$plist"
        ok "Stopped the server helper."
        return 0
    fi
    new="$(helper_agent_plist)"
    if [ -f "$plist" ] && [ "$(cat "$plist")" = "$new" ] &&
        launchctl print "$domain/$HELPER_AGENT_LABEL" >/dev/null 2>&1; then
        return 0
    fi
    mkdir -p "$(dirname "$plist")"
    launchctl bootout "$domain/$HELPER_AGENT_LABEL" >/dev/null 2>&1 || true
    printf '%s\n' "$new" > "$plist"
    if launchctl bootstrap "$domain" "$plist" >/dev/null 2>&1; then
        ok "The server helper is running: the D-cubby Mac app can manage this server."
    else
        warn "Couldn't start the server helper (launchctl refused; are you logged in to this Mac's"
        warn "desktop?). It starts at your next login: $plist"
    fi
}

# Linux: a systemd unit. As root, a system unit; otherwise a user unit, kept running after
# you log out (loginctl enable-linger).
helper_unit_file() {
    if [ "$(id -u)" = 0 ]; then echo "/etc/systemd/system/$HELPER_UNIT"
    else echo "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$HELPER_UNIT"; fi
}
helper_systemctl() { if [ "$(id -u)" = 0 ]; then systemctl "$@"; else systemctl --user "$@"; fi; }
helper_unit() {
    local target=default.target
    [ "$(id -u)" = 0 ] && target=multi-user.target
    cat <<UNIT
[Unit]
Description=D-cubby server helper ($ROOT)
After=docker.service

[Service]
ExecStart="$DCUBBY_SELF" --home "$ROOT" helper run
Environment="PATH=$(helper_path)"
Restart=always
RestartSec=5

[Install]
WantedBy=$target
UNIT
}
helper_agent_linux() {
    local unit new
    command -v systemctl >/dev/null 2>&1 || {
        [ "${SERVER_HELPER:-off}" = on ] && warn "No systemd here: keep the server helper running yourself with: dcubby helper run"
        return 0
    }
    unit="$(helper_unit_file)"
    if [ "${SERVER_HELPER:-off}" != on ]; then
        [ -f "$unit" ] || return 0
        helper_systemctl disable --now "$HELPER_UNIT" >/dev/null 2>&1 || true
        rm -f "$unit"
        helper_systemctl daemon-reload >/dev/null 2>&1 || true
        ok "Stopped the server helper."
        return 0
    fi
    case "$DCUBBY_SELF$ROOT" in *'"'*|*\\*|*'%'*|*'$'*)
        warn "The server helper can't be started from a folder whose name has \" \\ % or \$ in it: run dcubby helper run yourself"
        return 0 ;;
    esac
    new="$(helper_unit)"
    if [ -f "$unit" ] && [ "$(cat "$unit")" = "$new" ] && helper_systemctl is-active --quiet "$HELPER_UNIT" 2>/dev/null; then
        return 0
    fi
    mkdir -p "$(dirname "$unit")"
    printf '%s\n' "$new" > "$unit"
    if [ "$(id -u)" != 0 ]; then
        loginctl enable-linger "$(id -un)" >/dev/null 2>&1 ||
            warn "Couldn't keep your services running after you log out: sudo loginctl enable-linger $(id -un)"
    fi
    if helper_systemctl daemon-reload >/dev/null 2>&1 && helper_systemctl enable "$HELPER_UNIT" >/dev/null 2>&1 &&
        helper_systemctl restart "$HELPER_UNIT" >/dev/null 2>&1; then
        ok "The server helper is running: the D-cubby Mac app can manage this server."
    else
        warn "Couldn't start the server helper with systemd ($unit). Start it with: dcubby helper run"
    fi
}

# Brings the helper in line with SERVER_HELPER: starts, updates or stops it.
apply_helper() {
    # Run by the helper itself (a restore from the Mac app): leave it running.
    [ -n "${DCUBBY_HELPER_JOB:-}" ] && return 0
    helper_on && prepare_helper_dir
    if [ "${SERVER_HELPER:-off}" = on ] && [ -z "${DCUBBY_SELF:-}" ]; then
        warn "The server helper is on, but this wasn't run through dcubby, so it can't be started: dcubby helper on"
        return 0
    fi
    if is_macos; then helper_agent_mac; else helper_agent_linux; fi
    return 0
}

# Has the helper written its heartbeat in the last minute? For --check and --status.
helper_running() { [ -f "$HELPER_DIR/heartbeat" ] && [ -n "$(find "$HELPER_DIR/heartbeat" -mmin -1 2>/dev/null)" ]; }

# The address of the public page that hands out the LAN HTTPS root certificate.
trust_url() { printf 'http://%s/trust' "${CADDY_SITE_ADDRESS:-localhost}"; }

configure_lan_https() {
    local host lan prev_site="" prev_extra="" suggested=""
    lan="$(lan_ip)"
    # The address this install used before: kept working when it moves to a .local name.
    if [ "${CADDY_TLS:-}" = internal ]; then prev_site="${CADDY_SITE_ADDRESS:-}"; prev_extra="${CADDY_EXTRA_NAMES:-}"; fi
    ask_bonjour
    host="${APP_HOST:-}"
    if [ -z "$host" ]; then
        host="$(printf '%s' "${APP_URL:-}" | sed -e 's#^https\{0,1\}://##' -e 's#[:/].*##')"
    fi
    case "$host" in ''|localhost|127.*) host="${lan:-}" ;; esac
    if [ "$BONJOUR" = on ] && [ -z "${APP_HOST:-}" ]; then
        # On a Mac, D-cubby is announced under the Mac's own name, so suggest that one even
        # when the current address is another .local name (set up by hand, or before Bonjour).
        if is_macos; then suggested="$(mac_local_name)"
        else case "$host" in *.local) ;; *) suggested="$(free_local_name)" ;; esac; fi
        [ -n "$suggested" ] && host="$suggested"
    fi
    echo "Use a .local name (it keeps working when the IP address changes), this server's IP"
    echo "address, or a name every computer here can look up. The certificate is made for"
    echo "exactly that address: people must use it."
    while true; do
        ask host "Address people will use (IP or name)" "$host"
        host="$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]' | sed -e 's#^https\{0,1\}://##' -e 's#/.*##' -e 's#\.$##')"
        case "$host" in
            '') ;;
            localhost|127.*) warn "Other computers can't reach $host. Use this server's address${lan:+ ($lan)}." ;;
            *:*) warn "Use an IPv4 address (like ${lan:-10.0.0.5}) or a name." ;;
            *.*.local) warn "Use one word before .local (like dcubby.local)." ;;
            *.local)
                if [ "$BONJOUR" != on ]; then
                    warn "Only Bonjour makes $host reach this server. Announce D-cubby on this network,"
                    warn "or use the IP address${lan:+ ($lan)}."
                    [ "$INTERACTIVE" = true ] || die "APP_HOST: a .local name needs BONJOUR=on"
                    yes_no "Announce D-cubby on this network?" y && BONJOUR=on
                    continue
                fi
                if is_macos && [ "$host" != "$(mac_local_name)" ]; then
                    warn "On a Mac, D-cubby is announced under the Mac's own name: $(mac_local_name). Use that,"
                    warn "or change the Mac's name in System Settings > General > Sharing first."
                    [ "$INTERACTIVE" = true ] || die "APP_HOST must be $(mac_local_name) on this Mac"
                    host="$(mac_local_name)"
                    continue
                fi
                if ! is_macos && local_name_taken "$host"; then
                    warn "Another device on this network already answers for $host."
                    [ "$INTERACTIVE" = true ] || die "APP_HOST: $host is taken on this network"
                    host="$(free_local_name)"
                    continue
                fi
                break ;;
            *) break ;;
        esac
        [ "$INTERACTIVE" = true ] || die "APP_HOST must be this server's address on the network"
        host="${lan:-}"
    done
    HTTP_PORT=80; HTTPS_PORT=443
    CADDY_TLS=internal
    CADDY_SITE_ADDRESS="$host"
    APP_URL="https://$host"
    RAILS_DISABLE_SSL=false

    # The .local name the bonjour service answers for. With an IP address, any free name: the
    # Mac app reads the address from the announcement, not from the name.
    BONJOUR_NAME=""
    if [ "$BONJOUR" = on ] && ! is_macos; then
        case "$host" in *.local) BONJOUR_NAME="$host" ;; *) BONJOUR_NAME="$(free_local_name)" ;; esac
    fi

    # Moving from an address that computers already use: keep it on the certificate too.
    CADDY_EXTRA_NAMES=""
    if [ "$prev_site" = "$host" ]; then
        CADDY_EXTRA_NAMES="$prev_extra"
    elif [ -n "$prev_site" ] && is_ip_address "$prev_site"; then
        echo "Computers and the Mac app set up with https://$prev_site can keep using it (until the"
        echo "router gives this server another address)."
        if yes_no "Keep https://$prev_site working too?" y; then CADDY_EXTRA_NAMES="$prev_site"; fi
    fi
    # Clients that connect to an IP address send no name: give them that address's certificate.
    CADDY_DEFAULT_SNI="$host"
    local name
    for name in $CADDY_EXTRA_NAMES; do
        if ! is_ip_address "$host" && is_ip_address "$name"; then CADDY_DEFAULT_SNI="$name"; break; fi
    done

    info "Each computer that opens D-cubby must trust its certificate authority once. After"
    info "the install, open $(trust_url) on each one (or use $(cli_hint ca-cert));"
    info "the steps are in the install guide."
    if [ -n "${CADDY_LOCAL_CA:-}" ]; then
        ok "Keeping this server's certificate authority, so computers that trust it keep working."
    fi
    if is_private_ipv4 "$host"; then
        info "Keep $host for this server: in your router's settings, reserve that address for it"
        info "(often called a DHCP reservation or a fixed IP). The certificate is only valid for it."
    fi
}

# ---------------------------------------------------------------------------------------
# Behind Cloudflare's proxy (CADDY_TLS=cloudflare). Caddy serves a Cloudflare Origin
# Certificate, which only Cloudflare trusts. .env keeps the certificate and its key
# (CLOUDFLARE_ORIGIN_CERT and _KEY, base64 PEM), so backups include them (encrypted);
# start_stack copies them into the caddy_data volume, where the Caddyfile reads them.
# ---------------------------------------------------------------------------------------
ORIGIN_DIR=/data/dcubby

origin_cert_pem() { printf '%s' "${CLOUDFLARE_ORIGIN_CERT:-}" | openssl base64 -d -A; }

# The DNS names a certificate (PEM in $1) is for, one per line.
cert_names() {
    printf '%s\n' "$1" | openssl x509 -noout -text 2>/dev/null |
        awk '/Subject Alternative Name/ { getline; print }' | tr ',' '\n' |
        sed -n 's/^[[:space:]]*DNS:\(.*\)$/\1/p'
}

# cert_covers NAMES DOMAIN: whether one of the names (one per line) is DOMAIN, or a wildcard
# for it (*.example.org covers dam.example.org, not example.org or a.b.example.org).
cert_covers() {
    local name
    while IFS= read -r name; do
        [ "$name" = "$2" ] && return 0
        case "$name" in '*.'*) [ "${2#*.}" = "${name#\*.}" ] && return 0 ;; esac
    done <<< "$1"
    return 1
}

# The certificate's names and end date, for the review.
origin_cert_summary() {
    local pem end
    pem="$(origin_cert_pem 2>/dev/null || true)"
    end="$(printf '%s\n' "$pem" | openssl x509 -noout -enddate 2>/dev/null | sed 's/^notAfter=//')"
    if [ -z "$end" ]; then echo "(unreadable)"; return; fi
    echo "Origin Certificate for $(cert_names "$pem" | tr '\n' ' ')(ends $end)"
}

# origin_problem CERT KEY DOMAIN: why this certificate and key (PEM) can't serve DOMAIN
# behind Cloudflare, or nothing when they can.
origin_problem() {
    local cert="$1" key="$2" domain="$3" names cert_pub key_pub
    if ! printf '%s\n' "$cert" | openssl x509 -noout >/dev/null 2>&1; then
        echo "the certificate isn't a PEM certificate"; return
    fi
    if ! printf '%s\n' "$cert" | openssl x509 -noout -issuer 2>/dev/null | grep -qi "CloudFlare Origin"; then
        echo "it isn't a Cloudflare Origin Certificate"; return
    fi
    cert_pub="$(printf '%s\n' "$cert" | openssl x509 -noout -pubkey 2>/dev/null)"
    key_pub="$(printf '%s\n' "$key" | openssl pkey -pubout -passin pass: 2>/dev/null || true)"
    if [ -z "$key_pub" ]; then echo "the private key isn't a PEM private key (without a password)"; return; fi
    if [ "$cert_pub" != "$key_pub" ]; then echo "the private key doesn't belong to the certificate"; return; fi
    names="$(cert_names "$cert")"
    if ! cert_covers "$names" "$domain"; then
        echo "it is for $(printf '%s' "$names" | tr '\n' ' ' | sed 's/ $//'), not $domain"; return
    fi
    if ! printf '%s\n' "$cert" | openssl x509 -noout -checkend 0 >/dev/null 2>&1; then
        echo "it has expired"; return
    fi
}

# read_pem VAR "what" [hidden] — reads a pasted PEM block (BEGIN line to END line) into VAR.
# Hidden doesn't show the text, for a private key. Stray carriage returns and the terminal's
# paste markers are dropped; text before the BEGIN line is ignored.
read_pem() {
    local var="$1" what="$2" hidden="${3:-}" line pem="" count=0 started=false
    echo -e "${BOLD}Paste the ${what}${NC}, from its -----BEGIN line to its -----END line:"
    # Echo stays off for the whole paste (read -s per line would show lines between reads).
    if [ -n "$hidden" ] && [ -t 0 ]; then stty -echo; STTY_HIDDEN=true; fi
    while true; do
        IFS= read -r line || break
        line="${line//$'\r'/}"; line="${line//$'\e[200~'/}"; line="${line//$'\e[201~'/}"
        line="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        case "$line" in -----BEGIN*) started=true ;; esac
        [ "$started" = true ] || continue
        pem="${pem}${line}"$'\n'
        count=$((count + 1))
        case "$line" in -----END*-----) break ;; esac
        [ "$count" -lt 500 ] || break
    done
    if [ "${STTY_HIDDEN:-}" = true ]; then stty echo; STTY_HIDDEN=""; echo ""; fi
    printf -v "$var" '%s' "${pem%$'\n'}"
}

# Puts the Origin Certificate and key for DOMAIN in CLOUDFLARE_ORIGIN_CERT and _KEY. They
# come from files (--origin-cert/--origin-key, or CLOUDFLARE_ORIGIN_CERT_FILE/_KEY_FILE), else
# are pasted in; the current pair is kept when it still fits and nothing new was given.
configure_origin_cert() {
    local domain="$1" problem cert key
    local cert_file="${ORIGIN_CERT_OPT:-${CLOUDFLARE_ORIGIN_CERT_FILE:-}}"
    local key_file="${ORIGIN_KEY_OPT:-${CLOUDFLARE_ORIGIN_KEY_FILE:-}}"
    if [ -z "$cert_file$key_file" ] && [ -n "${CLOUDFLARE_ORIGIN_CERT:-}" ] && [ -n "${CLOUDFLARE_ORIGIN_KEY:-}" ]; then
        cert="$(origin_cert_pem 2>/dev/null || true)"
        key="$(printf '%s' "$CLOUDFLARE_ORIGIN_KEY" | openssl base64 -d -A 2>/dev/null || true)"
        problem="$(origin_problem "$cert" "$key" "$domain")"
        if [ -n "$problem" ]; then
            warn "The current Origin Certificate can't be used: $problem."
        elif [ "$INTERACTIVE" != true ] || yes_no "Keep the current $(origin_cert_summary)?" y; then
            ok "Keeping the current Origin Certificate."
            return 0
        fi
    fi
    if [ -n "$cert_file$key_file" ] || [ "$INTERACTIVE" != true ]; then
        [ -n "$cert_file" ] && [ -n "$key_file" ] ||
            die "Behind Cloudflare, give the Origin Certificate and its key: --origin-cert FILE --origin-key FILE"
        cert_file="$(caller_path "$cert_file")"; key_file="$(caller_path "$key_file")"
        [ -r "$cert_file" ] || die "Can't read $cert_file."
        [ -r "$key_file" ] || die "Can't read $key_file."
        cert="$(cat "$cert_file")"; key="$(cat "$key_file")"
        problem="$(origin_problem "$cert" "$key" "$domain")"
        [ -z "$problem" ] || die "The Origin Certificate can't be used: $problem."
    else
        echo ""
        echo "In Cloudflare, open SSL/TLS > Origin Server > Create Certificate. Keep the suggested"
        echo "names ($domain's domain and its wildcard, or add $domain) and the PEM format,"
        echo "then click Create. Cloudflare shows the certificate and its private key: copy each"
        echo "into this window when asked. Cloudflare shows the private key only once."
        while true; do
            echo ""
            read_pem cert "Origin Certificate"
            read_pem key "private key (it won't show as you paste)" hidden
            [ -n "$key" ] && ok "Private key received."
            problem="$(origin_problem "$cert" "$key" "$domain")"
            [ -z "$problem" ] && break
            warn "That can't be used: $problem."
            yes_no "Paste them again?" y || die "Nothing saved. Run the installer again with the certificate and key at hand."
        done
    fi
    CLOUDFLARE_ORIGIN_CERT="$(printf '%s\n' "$cert" | openssl base64 -A)"
    CLOUDFLARE_ORIGIN_KEY="$(printf '%s\n' "$key" | openssl base64 -A)"
    ok "$(origin_cert_summary)"
    if [ -n "$key_file" ]; then
        info "D-cubby keeps a copy in .env (and in backups, encrypted), so you can delete $key_file."
    else
        info "D-cubby keeps them in .env (and in backups, encrypted), and writes the files Caddy reads when it starts."
    fi
}

# DROP_ADDRESS: the DNS-only name for network drop folders, or empty for none.
configure_drop_address() {
    local domain="$1" drop="${DROP_ADDRESS:-}" resolved problem
    echo ""
    echo "Network drop folders (Finder, Windows Explorer) send each file whole, and Cloudflare's"
    echo "proxy refuses anything over 100 MB. A second name for drop folders, set to DNS only in"
    echo "Cloudflare, sends them straight to this server. That name shows this server's IP"
    echo "address, which the proxy otherwise hides. Without it, drops work up to 100 MB a file."
    if [ "$INTERACTIVE" = true ]; then
        if ! yes_no "Give drop folders their own address?" y; then
            DROP_ADDRESS=""
            return 0
        fi
        [ -n "$drop" ] || drop="drop.$domain"
    fi
    while true; do
        [ "$INTERACTIVE" = true ] && ask drop "Drop folder address" "$drop"
        drop="$(printf '%s' "$drop" | tr '[:upper:]' '[:lower:]' | sed -e 's#^https\{0,1\}://##' -e 's#/.*##')"
        [ -n "$drop" ] || break
        if [ "$drop" = "$domain" ]; then problem="it must differ from $domain"
        else case "$drop" in *.*) break ;; esac; problem="enter a full name like drop.$domain"; fi
        [ "$INTERACTIVE" = true ] || die "DROP_ADDRESS: $problem"
        warn "That can't be used: $problem."
        drop="drop.$domain"
    done
    DROP_ADDRESS="$drop"
    [ -n "$drop" ] || return 0
    resolved="$(resolve_names "$drop")"
    if [ -n "$resolved" ]; then ok "$drop points to: $resolved— make sure that's this server, not Cloudflare."
    else warn "$drop doesn't resolve yet. Add its DNS record (DNS only) pointing at this server."; fi
}

# The addresses a name resolves to, separated by spaces (empty when it doesn't resolve).
resolve_names() {
    if command -v getent >/dev/null 2>&1; then getent hosts "$1" 2>/dev/null | awk '{print $1}' | sort -u | tr '\n' ' ' || true
    elif command -v host >/dev/null 2>&1; then host "$1" 2>/dev/null | awk '/has (IPv6 )?address/ {print $NF}' | tr '\n' ' ' || true; fi
}

# What to set in Cloudflare's dashboard. Printed after the address step and the install.
cloudflare_steps() {
    [ "${CADDY_TLS:-}" = cloudflare ] || return 0
    echo ""
    echo "  In Cloudflare's dashboard for ${CADDY_SITE_ADDRESS}:"
    echo "  - DNS: the record for ${CADDY_SITE_ADDRESS} points at this server and is Proxied (orange cloud)."
    if [ -n "${DROP_ADDRESS:-}" ]; then
        echo "  - DNS: the record for ${DROP_ADDRESS} points at this server and is DNS only (grey"
        echo "    cloud). Ports 80 and 443 must stay open to everyone, for its Let's Encrypt certificate."
    fi
    echo "  - SSL/TLS: encryption mode Full (strict). With Flexible, pages redirect in a loop."
    cache_rule_step "${CADDY_SITE_ADDRESS}"
    echo -e "  Then check it with: ${BOLD}$(cli_hint check)${NC}"
}

# cache_rule_step DOMAIN — Cloudflare must never cache D-cubby (see "Turning off Cloudflare's
# caching" in the install guide): rules made for another site on the zone would otherwise
# hand one person's answers to others.
cache_rule_step() {
    echo "  - Caching > Cache Rules: create a rule for the hostname $1 (expression:"
    echo "    http.host eq \"$1\") with Bypass cache and Browser TTL: Respect origin TTL, placed Last."
    echo "    Rules made for another site on this domain would otherwise cache D-cubby's answers."
}

# What to set in the Cloudflare Tunnel. Printed after the address step and the install.
tunnel_remote() { [ "${CADDY_TLS:-}" = tunnel ] && [ "${TUNNEL_CONNECTOR:-local}" = remote ]; }

# Where the tunnel (or the proxy in front of D-cubby) sends requests: localhost when
# cloudflared runs on this machine, this machine's network address when it runs on another.
tunnel_service() {
    local host=localhost
    if tunnel_remote; then host="$(lan_ip)"; [ -n "$host" ] || host="<this machine's address>"; fi
    printf 'http://%s:%s' "$host" "${HTTP_PORT:-80}"
}

tunnel_steps() {
    [ "${CADDY_TLS:-}" = tunnel ] || return 0
    local domain="${APP_URL#https://}" service
    service="$(tunnel_service)"
    echo ""
    echo "  In your Cloudflare Tunnel, send ${domain} to D-cubby:"
    echo -e "    ${BOLD}${domain}  ->  ${service}${NC}"
    echo "  - In Cloudflare's dashboard: Zero Trust > Networks > Tunnels > your tunnel > Edit, then"
    echo "    add a public hostname (published application route) with that name and service."
    echo "    Cloudflare adds the DNS record for it: a CNAME to the tunnel. Delete any A or AAAA"
    echo "    record for ${domain} first; it would send Cloudflare to a server instead of the tunnel."
    echo "  - Or, with a tunnel set up in cloudflared's config.yml, add these lines under ingress:,"
    echo "    above the last rule, then restart cloudflared:"
    echo "      - hostname: ${domain}"
    echo "        service: ${service}"
    if tunnel_remote; then
        echo "  If a reverse proxy on the tunnel's machine (such as Caddy) sends each domain to its app,"
        echo "  send ${domain} to ${service} there instead, over plain HTTP. In a Caddyfile:"
        echo "      http://${domain} {"
        echo "          reverse_proxy ${service#http://}"
        echo "      }"
        echo "  Keep this machine reachable only from the tunnel's machine: a VM on a host-only or"
        echo "  shared (NAT) network, or a firewall. Anything else that reaches port ${HTTP_PORT:-80} gets around Cloudflare."
    else
        echo "  If cloudflared runs in a Docker container, use host.docker.internal instead of localhost."
    fi
    cache_rule_step "${domain}"
    echo "  Network drops (Finder, Windows Explorer) are limited to 100 MB a file through the tunnel."
    echo -e "  Then check it with: ${BOLD}$(cli_hint check)${NC}"
}

# After starting with a tunnel: the site through Cloudflare, so a missing DNS record or one
# that isn't the tunnel's (an A record) shows now, not as a browser error later. A proxied
# CNAME and a proxied A record look the same in DNS (both give Cloudflare's addresses), so
# this asks the site itself (CloudflareTunnel in the API says which it is). An interactive
# install can fix it in Cloudflare and check again.
tunnel_site_check() {
    [ "${CADDY_TLS:-}" = tunnel ] || return 0
    echo ""
    while true; do
        info "Checking ${APP_URL} through Cloudflare…"
        dc "$ENV_FILE" exec -T -e RAILS_LOG_LEVEL=warn api bin/rails d_cubby:check:tunnel 2>&1 && return 0
        if [ "$INTERACTIVE" != true ]; then
            warn "Fix it in Cloudflare, then check again with: $(cli_hint check)"
            return 0
        fi
        yes_no "Check again (after changing the tunnel or DNS in Cloudflare)?" y || return 0
    done
}

# Through a tunnel on this machine, D-cubby must answer on 127.0.0.1 (where cloudflared sends
# requests) and nowhere else: an answer on the network address would get around Cloudflare.
# Through a tunnel on another machine, it must answer on its network address.
tunnel_port_check() {
    local port="${HTTP_PORT:-80}" lan status=0
    lan="$(lan_ip)"
    if tunnel_remote; then
        if [ -z "$lan" ]; then
            echo "FAIL tunnel: couldn't find this machine's network address, where the tunnel sends requests"; status=1
        elif curl -fsS -m 5 -o /dev/null "http://$lan:$port/health" 2>/dev/null; then
            echo "OK   tunnel: D-cubby answers at http://$lan:$port, where the tunnel's machine sends requests"
        else
            echo "FAIL tunnel: D-cubby doesn't answer at http://$lan:$port (is it running? $(cli_hint start))"; status=1
        fi
        return $status
    fi
    if curl -fsS -m 5 -o /dev/null "http://127.0.0.1:$port/health" 2>/dev/null; then
        echo "OK   tunnel: D-cubby answers at http://localhost:$port, where the tunnel sends requests"
    else
        echo "FAIL tunnel: D-cubby doesn't answer at http://localhost:$port (is it running? $(cli_hint start))"; status=1
    fi
    if [ -n "$lan" ] && curl -fsS -m 3 -o /dev/null "http://$lan:$port/health" 2>/dev/null; then
        echo "FAIL tunnel: D-cubby also answers at http://$lan:$port, around Cloudflare. Run $(cli_hint reconfigure)"
        echo "     to publish it on 127.0.0.1 only, or to say that the tunnel runs on another machine."; status=1
    fi
    return $status
}

# Asks for the domain name into the variable named $1, lower case, without a scheme or path.
ask_domain() {
    local d="${!1}"
    while true; do
        ask d "Domain name (e.g. dam.example.org)" "$d"
        d="$(echo "$d" | tr '[:upper:]' '[:lower:]' | sed -e 's#^https\{0,1\}://##' -e 's#/.*##')"
        case "$d" in *.*) break ;; esac
        [ "$INTERACTIVE" = true ] || die "APP_DOMAIN must be a domain name"
        echo "Enter a full domain name like dam.example.org."
    done
    printf -v "$1" '%s' "$d"
}

configure_address() {
    step "Address"
    echo "With a domain name pointing at this server, D-cubby gets a free HTTPS certificate"
    echo "automatically (ports 80 and 443 must be reachable from the internet)."
    echo "On a private network without a domain, D-cubby can make its own HTTPS certificates:"
    echo "each computer then trusts D-cubby's certificate authority once. The Mac app and"
    echo "network drops (Finder, Windows Explorer) need HTTPS. Plain HTTP works in a browser only."
    echo "Behind Cloudflare's proxy, D-cubby uses a Cloudflare Origin Certificate instead."
    echo "Through a Cloudflare Tunnel (cloudflared) you already run, here or on another machine"
    echo "such as this VM's host, no ports need to be open: Cloudflare handles HTTPS, and the"
    echo "tunnel passes requests to D-cubby."
    local mode domain host port prev_tls="${CADDY_TLS:-}"
    # Default to HTTPS (recommended) unless the current settings use plain HTTP or LAN HTTPS.
    case "${CADDY_SITE_ADDRESS:-}" in :*) mode=http ;; *) mode=https ;; esac
    [ "${CADDY_TLS:-}" = internal ] && mode=lan
    [ "${CADDY_TLS:-}" = cloudflare ] && mode=cloudflare
    [ "${CADDY_TLS:-}" = tunnel ] && mode=tunnel
    if [ -n "${APP_DOMAIN:-}" ]; then
        case "${CADDY_TLS:-}" in
            cloudflare|tunnel) mode="$CADDY_TLS" ;;
            *) mode=https ;;
        esac
    fi
    if [ -n "${APP_HOST:-}" ]; then
        if [ "${CADDY_TLS:-}" = internal ]; then mode=lan; else mode=http; fi
    fi
    choose mode "How will people reach D-cubby?" \
        "https|A domain name, with HTTPS (recommended)" \
        "cloudflare|A domain name behind Cloudflare's proxy (Cloudflare Origin Certificate)" \
        "tunnel|A domain name through a Cloudflare Tunnel you already run (cloudflared)" \
        "lan|An address on this network, with HTTPS from D-cubby's own certificate authority" \
        "http|An IP address or local name, plain HTTP (browsers only)"

    if [ "$mode" = lan ]; then
        configure_lan_https
    elif [ "$mode" = tunnel ]; then
        configure_tunnel_address
    elif [ "$mode" = https ] || [ "$mode" = cloudflare ]; then
        domain="${APP_DOMAIN:-${CADDY_SITE_ADDRESS:-}}"
        ask_domain domain
        local resolved
        resolved="$(resolve_names "$domain")"
        if [ -z "$resolved" ]; then
            warn "$domain doesn't resolve yet. Create a DNS A/AAAA record pointing at this server; HTTPS starts working once it does."
        elif [ "$mode" = cloudflare ]; then
            ok "$domain points to: $resolved(with the record Proxied, these are Cloudflare's addresses)."
        else
            ok "$domain points to: $resolved— make sure that's this server."
        fi
        HTTP_PORT=80; HTTPS_PORT=443
        CADDY_SITE_ADDRESS="$domain"
        CADDY_EXTRA_NAMES=""; CADDY_DEFAULT_SNI=""
        CADDY_TLS=auto
        if [ "$mode" = cloudflare ]; then
            CADDY_TLS=cloudflare
            configure_origin_cert "$domain"
            configure_drop_address "$domain"
        fi
        APP_URL="https://$domain"
        RAILS_DISABLE_SSL=false
        # A server with a public domain is found by its name; nothing to announce.
        BONJOUR=off; BONJOUR_NAME=""
    else
        host="${APP_HOST:-}"
        if [ -z "$host" ]; then
            host="$(printf '%s' "${APP_URL:-}" | sed -e 's#^https\{0,1\}://##' -e 's#[:/].*##')"
        fi
        local lan
        lan="$(lan_ip)"
        [ -n "$host" ] || host="${lan:-localhost}"
        echo "Use this server's IP address: browsers open plain-HTTP IP addresses, but they"
        echo "often switch names to https://, which a plain-HTTP D-cubby can't answer."
        while true; do
            ask host "Address people will use (IP or name)" "$host"
            host="$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]' | sed -e 's#^https\{0,1\}://##' -e 's#/.*##')"
            [ -n "$host" ] || { host="${lan:-localhost}"; continue; }
            if is_ip_address "$host" || [ "$host" = localhost ]; then break; fi
            if https_only_tld "$host"; then
                warn "Browsers always use HTTPS for names ending in .${host##*.}, so $host can't work over plain HTTP."
                [ "$INTERACTIVE" = true ] || die "APP_HOST: use the IP address, or a name that doesn't end in .${host##*.}"
                warn "Use the IP address${lan:+ ($lan)}, or another name."
                host="${lan:-}"
                continue
            fi
            warn "Browsers may switch $host to https:// and fail to connect. With a name, people"
            warn "have to type http://$host in full. The IP address${lan:+ ($lan)} avoids that."
            [ "$INTERACTIVE" = true ] || break
            yes_no "Use $host anyway?" n && break
            host="${lan:-}"
        done
        port="${HTTP_PORT:-80}"
        ask port "Port" "$port"
        case "$port" in *[!0-9]*|'') die "port must be a number" ;; esac
        HTTP_PORT="$port"; HTTPS_PORT="${HTTPS_PORT:-443}"
        CADDY_SITE_ADDRESS=":80"
        CADDY_EXTRA_NAMES=""; CADDY_DEFAULT_SNI=""
        CADDY_TLS=auto
        if [ "$port" = 80 ]; then APP_URL="http://$host"; else APP_URL="http://$host:$port"; fi
        RAILS_DISABLE_SSL=true
        ask_bonjour
        BONJOUR_NAME=""
        if [ "$BONJOUR" = on ] && ! is_macos; then BONJOUR_NAME="$(free_local_name)"; fi
        warn "Plain HTTP: passwords and files travel unencrypted. Use this only on a trusted network."
        if is_private_ipv4 "$host"; then
            info "Keep $host for this server: in your router's settings, reserve that address for it"
            info "(often called a DHCP reservation or a fixed IP). Otherwise the router may give the"
            info "server another address after a restart, and people's links stop working."
        fi
    fi
    if [ "$FRESH_INSTALL" = true ]; then
        port_in_use "$HTTP_PORT" && warn "Port $HTTP_PORT is already in use on this server; D-cubby can't start until it's free."
        [ "$mode" != http ] && [ "$mode" != tunnel ] && port_in_use "$HTTPS_PORT" && warn "Port $HTTPS_PORT is already in use on this server."
    fi
    if [ "$CADDY_TLS" != cloudflare ]; then
        CLOUDFLARE_ORIGIN_CERT=""; CLOUDFLARE_ORIGIN_KEY=""; DROP_ADDRESS=""
        # start_stack takes the certificate and key out of Caddy's data.
        [ "$prev_tls" = cloudflare ] && REMOVE_ORIGIN=true
    fi
    ok "D-cubby will be at $APP_URL"
    cloudflare_steps
    tunnel_steps
}

# Through a Cloudflare Tunnel: Caddy answers plain HTTP on a port that only this server can
# reach (127.0.0.1; see write_override), or, when cloudflared runs on another machine (such
# as this VM's host), on this machine's network address. Cloudflare serves HTTPS.
configure_tunnel_address() {
    local domain port resolved
    # The address of a domain install that isn't a tunnel yet is its domain name; a tunnel
    # install's site address is :80, so its domain comes from APP_URL.
    domain="${APP_DOMAIN:-}"
    if [ -z "$domain" ]; then
        case "${APP_URL:-}" in https://*) domain="${APP_URL#https://}" ;; esac
        domain="${domain%%[:/]*}"
    fi
    ask_domain domain
    resolved="$(resolve_names "$domain")"
    if [ -z "$resolved" ]; then
        warn "$domain doesn't resolve yet. Adding it to your tunnel creates its DNS record."
    else
        ok "$domain points to: $resolved(through a tunnel, these are Cloudflare's addresses)."
    fi
    TUNNEL_CONNECTOR="${TUNNEL_CONNECTOR:-local}"
    choose TUNNEL_CONNECTOR "Where does cloudflared run?" \
        "local|On this machine" \
        "remote|On another machine that sends requests here (such as the host of this VM, maybe through a reverse proxy)"
    case "$TUNNEL_CONNECTOR" in local|remote) ;; *) die "TUNNEL_CONNECTOR must be local or remote" ;; esac
    if [ "$TUNNEL_CONNECTOR" = remote ]; then
        echo "The tunnel's machine sends requests to a port on this machine's network address."
    else
        echo "The tunnel sends requests to a port on this server, which only this server can reach."
    fi
    while true; do
        port="${HTTP_PORT:-80}"
        ask port "Port for the tunnel to send requests to" "$port"
        case "$port" in *[!0-9]*|'') ;; *) [ "$port" -ge 1 ] && [ "$port" -le 65535 ] && break ;; esac
        [ "$INTERACTIVE" = true ] || die "HTTP_PORT must be a port number"
        echo "Enter a number from 1 to 65535."
        HTTP_PORT=""
    done
    HTTP_PORT="$port"; HTTPS_PORT="${HTTPS_PORT:-443}"
    CADDY_SITE_ADDRESS=":80"
    CADDY_EXTRA_NAMES=""; CADDY_DEFAULT_SNI=""
    CADDY_TLS=tunnel
    APP_URL="https://$domain"
    RAILS_DISABLE_SSL=false
    # A server with a public domain is found by its name; nothing to announce.
    BONJOUR=off; BONJOUR_NAME=""
    info "Network drops (Finder, Windows Explorer) are limited to 100 MB a file through a"
    info "tunnel: Cloudflare refuses larger requests. The web app and the Mac app upload larger"
    info "files in pieces."
}

configure_storage() {
    while true; do
        step "File storage"
        choose STORAGE_PROVIDER "Where should uploaded files be stored?" \
            "local|On this server's disk" \
            "s3|S3-compatible object storage (AWS S3, Cloudflare R2, Backblaze B2, Wasabi, your own MinIO/Garage…)"
        if [ "$STORAGE_PROVIDER" = local ]; then
            if [ "$INTERACTIVE" = true ]; then
                local where=volume
                [ -z "${STORAGE_HOST_PATH:-}" ] || where=folder
                choose where "Where on this server?" \
                    "volume|In a Docker volume (Docker manages it; simplest)" \
                    "folder|In a folder I choose (for example on a large data disk)"
                if [ "$where" = folder ]; then
                    pick_folder STORAGE_HOST_PATH "Which disk should hold the files?" create d-cubby-files "$(storage_folder_owner)"
                else
                    STORAGE_HOST_PATH=""
                fi
            fi
            if [ -n "$STORAGE_HOST_PATH" ]; then
                case "$STORAGE_HOST_PATH" in
                    /*) ;;
                    *) die "STORAGE_HOST_PATH must be a full path starting with /, for example $(example_folder d-cubby-files)" ;;
                esac
                mkdir -p "$STORAGE_HOST_PATH" 2>/dev/null || die "couldn't create $STORAGE_HOST_PATH (run as a user who can, or create it first)"
                # The app runs as uid 1000 inside the container. On macOS, Docker Desktop and
                # OrbStack map files to the signed-in user, so their own folder needs nothing.
                if [ "$(uname -s)" = Darwin ] && [ "$(id -u)" != 0 ]; then
                    :
                elif [ "$(stat -c %u "$STORAGE_HOST_PATH" 2>/dev/null)" != 1000 ]; then
                    chown 1000:1000 "$STORAGE_HOST_PATH" 2>/dev/null || \
                        warn "Couldn't hand $STORAGE_HOST_PATH to uid 1000. If uploads fail, run: sudo chown -R 1000:1000 $STORAGE_HOST_PATH"
                fi
            fi
            S3_ENDPOINT=""; S3_BUCKET=""; S3_ACCESS_KEY_ID=""; S3_SECRET_ACCESS_KEY=""; S3_FORCE_PATH_STYLE=""; S3_PUBLIC_ENDPOINT=""
        else
            STORAGE_HOST_PATH=""
            ask S3_ENDPOINT "Endpoint URL (empty for AWS S3)" "${S3_ENDPOINT:-}"
            ask S3_REGION "Region (R2: auto)" "${S3_REGION:-us-east-1}"
            ask S3_BUCKET "Bucket (create it first)" "${S3_BUCKET:-}"
            ask S3_ACCESS_KEY_ID "Access key ID" "${S3_ACCESS_KEY_ID:-}"
            ask_secret S3_SECRET_ACCESS_KEY "Secret access key"
            [ -n "$S3_BUCKET" ] && [ -n "$S3_ACCESS_KEY_ID" ] && [ -n "$S3_SECRET_ACCESS_KEY" ] || die "S3 needs a bucket, access key ID and secret access key"
            if [ -n "$S3_ENDPOINT" ]; then S3_FORCE_PATH_STYLE="${S3_FORCE_PATH_STYLE:-true}"; else S3_FORCE_PATH_STYLE=false; fi
            # Browsers upload straight to the bucket, which an https site can only do over https.
            case "$S3_ENDPOINT" in
                http://*)
                    if [ "$INTERACTIVE" = true ]; then
                        echo "Browsers upload files straight to the bucket when they can reach it over https."
                        echo "If it has an https address for browsers (for example through a reverse proxy), enter it;"
                        echo "otherwise leave this empty and uploads go through this server."
                    fi
                    ask S3_PUBLIC_ENDPOINT "Bucket address for browsers (https, optional)" "${S3_PUBLIC_ENDPOINT:-}"
                    case "$S3_PUBLIC_ENDPOINT" in
                        ''|https://*) ;;
                        *) die "the bucket address for browsers must start with https://" ;;
                    esac
                    ;;
                *) S3_PUBLIC_ENDPOINT="" ;;
            esac
        fi
        test_integration storage && break
    done
    ok "Storage: $STORAGE_PROVIDER${STORAGE_HOST_PATH:+ ($STORAGE_HOST_PATH)}${S3_BUCKET:+ (bucket $S3_BUCKET)}"
}

configure_uploads() {
    step "Upload size"
    local size="${MAX_UPLOAD_SIZE_GB:-5}"
    ask size "Largest file people may upload, in GB" "$size"
    case "$size" in *[!0-9]*|''|0) die "enter a whole number of GB" ;; esac
    MAX_UPLOAD_SIZE_GB="$size"; DAM_MAX_FILE_SIZE_GB="$size"
}

configure_watched() {
    step "Watched folders (optional)"
    echo "D-cubby can import files that land in folders on this server: on local disks, USB"
    echo "drives, or network shares (NAS) already mounted here. D-cubby can only see the folders"
    echo "you attach here: each is shared with it read-only, under a short name."
    echo "Once D-cubby is running, add /watched/<name> under Settings → Watched folders to start"
    echo "importing."
    if [ "$MODE" != watchers ]; then
        echo "You can attach more folders later with: $(cli_hint watchers)"
    fi
    local mounts="${WATCHED_MOUNTS:-}" name path entry new="" watched_folder question
    if [ "$INTERACTIVE" = true ]; then
        if [ -n "$mounts" ]; then
            echo "Currently attached:"
            printf '%s\n' "$mounts" | tr ',' '\n' | sed -e 's|^\([^=]*\)=\(.*\)$|  /watched/\1  →  \2|'
            yes_no "Keep these?" y || mounts=""
        fi
        while true; do
            if [ -n "$mounts" ]; then question="Attach another folder?"; else question="Attach a folder for D-cubby to watch?"; fi
            yes_no "$question" n || break
            # Not "path": pick_folder has a local of that name, which would hide the answer.
            watched_folder=""
            pick_folder watched_folder "Which disk is the folder on?" create d-cubby-inbox "$(watched_folder_owner)" "${STORAGE_HOST_PATH:-}"
            [ -r "$watched_folder" ] || warn "$watched_folder isn't readable by this user; check that uid 1000 can read it."
            name="$(basename "$watched_folder" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9_-]/-/g')"
            ask name "Short name for it in D-cubby (it appears as /watched/<name>)" "$name"
            case "$name" in ''|*[!a-z0-9_-]*) warn "Use lowercase letters, digits, - and _."; continue ;; esac
            case ",$mounts" in *",$name="*) warn "/watched/$name is already attached. Choose another name."; continue ;; esac
            mounts="${mounts:+$mounts,}$name=$watched_folder"
            ok "Attached $watched_folder as /watched/$name"
        done
    fi
    # One entry per line, so folder paths may contain spaces.
    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        name="${entry%%=*}"; path="${entry#*=}"
        case "$name" in ''|*[!a-z0-9_-]*) die "WATCHED_MOUNTS: bad name '$name'" ;; esac
        case "$path" in /*) ;; *) die "WATCHED_MOUNTS: '$path' must be an absolute path" ;; esac
        [ -d "$path" ] || warn "WATCHED_MOUNTS: $path doesn't exist on this server (yet)."
        new="${new:+$new,}$name=$path"
    done < <(printf '%s\n' "$mounts" | tr ',' '\n')
    WATCHED_MOUNTS="$new"
}

write_override() {
    local entry name path svc helper=false
    helper_on && helper=true
    if [ -z "${WATCHED_MOUNTS:-}" ] && [ -z "${BACKUP_HOST_PATH:-}" ] && [ "${CADDY_TLS:-}" != tunnel ] && [ "$helper" = false ]; then
        rm -f "$OVERRIDE_FILE"
        return
    fi
    {
        echo "# Generated by install.sh from WATCHED_MOUNTS, BACKUP_HOST_PATH, CADDY_TLS and SERVER_HELPER in .env — don't edit; rerun ./install.sh --reconfigure."
        echo "services:"
        # Through a Cloudflare Tunnel, Caddy answers only over plain HTTP. With cloudflared on
        # this server, only this server may reach it: nothing on the network can get around
        # Cloudflare. With cloudflared on another machine, that machine reaches it here.
        if [ "${CADDY_TLS:-}" = tunnel ]; then
            echo "  caddy:"
            echo "    ports: !override"
            if tunnel_remote; then
                echo "      - \"${HTTP_PORT:-80}:80\""
            else
                echo "      - \"127.0.0.1:${HTTP_PORT:-80}:80\""
            fi
        fi
        [ -n "${WATCHED_MOUNTS:-}" ] || [ -n "${BACKUP_HOST_PATH:-}" ] || [ "$helper" = true ] || return 0
        for svc in api worker; do
            # The worker needs none of this when only the server helper is on.
            [ "$svc" = worker ] && [ -z "${WATCHED_MOUNTS:-}" ] && [ -z "${BACKUP_HOST_PATH:-}" ] && continue
            echo "  $svc:"
            if [ -n "${BACKUP_HOST_PATH:-}" ] || { [ "$helper" = true ] && [ "$svc" = api ]; }; then
                echo "    environment:"
                if [ -n "${BACKUP_HOST_PATH:-}" ]; then echo "      BACKUP_PATH: /backups"; fi
                # The server helper's folder, through which the API asks it to run dcubby
                # commands (only the API: it's the one that writes requests).
                if [ "$helper" = true ] && [ "$svc" = api ]; then echo "      SERVER_HELPER_PATH: /helper"; fi
            fi
            echo "    volumes:"
            if [ "$helper" = true ] && [ "$svc" = api ]; then
                echo "      - type: bind"
                echo "        source: \"$ROOT/helper\""
                echo "        target: /helper"
            fi
            if [ -n "${BACKUP_HOST_PATH:-}" ]; then
                echo "      - type: bind"
                echo "        source: \"$BACKUP_HOST_PATH\""
                echo "        target: /backups"
            fi
            while IFS= read -r entry; do
                [ -n "$entry" ] || continue
                name="${entry%%=*}"; path="${entry#*=}"
                echo "      - type: bind"
                echo "        source: \"$path\""
                echo "        target: /watched/$name"
                # Drop folders (keep-originals off) need write access to remove imported files.
                if [ "${WATCHED_FOLDER_KEEP_ORIGINALS:-true}" = false ]; then
                    echo "        read_only: false"
                else
                    echo "        read_only: true"
                fi
            done < <(printf '%s\n' "$WATCHED_MOUNTS" | tr ',' '\n')
        done
    } > "$OVERRIDE_FILE"
}

# The folders on this server that D-cubby's containers use, one "LABEL|PATH|COMMAND" a line:
# the library's files, the database, backups and each watched folder. COMMAND detaches the
# folder, for the ones D-cubby can do without.
host_folders() {
    local entry
    case "${STORAGE_HOST_PATH:-}" in /*) echo "Files|$STORAGE_HOST_PATH|" ;; esac
    case "${POSTGRES_HOST_PATH:-}" in /*) echo "Database|$POSTGRES_HOST_PATH|" ;; esac
    case "${BACKUP_HOST_PATH:-}" in /*) echo "Backups|$BACKUP_HOST_PATH|backups" ;; esac
    while IFS= read -r entry; do
        case "${entry#*=}" in /*) echo "Watched folder|${entry#*=}|watchers" ;; esac
    done < <(printf '%s\n' "${WATCHED_MOUNTS:-}" | tr ',' '\n')
}

# missing_drive PATH — the name of the drive PATH is on, when that drive isn't connected
# (a Mac mounts each drive at /Volumes/NAME).
missing_drive() {
    case "$1" in /Volumes/?*) ;; *) return 1 ;; esac
    local name="${1#/Volumes/}"
    name="${name%%/*}"
    [ -d "/Volumes/$name" ] && return 1
    printf '%s' "$name"
}

# check_host_folders [RETRY] — stops, saying which, when a folder D-cubby uses isn't there:
# most often a drive that isn't connected. Docker would otherwise create the containers that
# use it but leave them stopped, with only "mkdir /host_mnt/Volumes/…: permission denied" to
# say why (on Linux, it would make an empty folder in the drive's place and fill that).
# RETRY is the command to run once the folders are back (default: start D-cubby).
check_host_folders() {
    local retry="${1:-$(cli_hint start)}" label path command drive note missing="" drives="" detach=""
    while IFS='|' read -r label path command; do
        [ -d "$path" ] && continue
        drive="$(missing_drive "$path" || true)" note=""
        [ -z "$drive" ] || note="  (drive \"$drive\" isn't connected)"
        missing+="$(printf '  %-16s%s' "$label:" "$path")$note"$'\n'
        if [ -n "$drive" ]; then
            case "$drives" in *"\"$drive\""*) ;; *) drives+="${drives:+, }\"$drive\"" ;; esac
        fi
        if [ -n "$command" ]; then
            case "$detach" in *"$(cli_hint "$command")"*) ;; *) detach+="${detach:+ or }$(cli_hint "$command")" ;; esac
        fi
    done < <(host_folders)
    [ -n "$missing" ] || return 0
    echo -e "${RED}✗ D-cubby can't start: these folders it uses aren't there.${NC}" >&2
    printf '%s' "$missing" >&2
    if [ -n "$detach" ]; then
        echo "(To stop using a watched folder or the backup folder instead: $detach)" >&2
    fi
    if [ -n "$drives" ]; then
        case "$drives" in *,*) die "Connect the drives ($drives), then run: $retry" ;; esac
        die "Connect the drive $drives, then run: $retry"
    else die "If a folder is on a drive, connect the drive. Then run: $retry"; fi
}

# The email service an SMTP server belongs to, from its address: brevo, postmark, sendgrid,
# mailgun, ses, resend, google, or other.
email_provider_for() {  # email_provider_for HOST
    case "$1" in
        smtp-relay.brevo.com|smtp-relay.sendinblue.com) echo brevo ;;
        smtp.postmarkapp.com) echo postmark ;;
        smtp.sendgrid.net) echo sendgrid ;;
        smtp.mailgun.org|smtp.eu.mailgun.org) echo mailgun ;;
        email-smtp.*.amazonaws.com) echo ses ;;
        smtp.resend.com) echo resend ;;
        smtp.gmail.com) echo google ;;
        *) echo other ;;
    esac
}

# Fills in the server of a known email service, says where its login and password come from,
# and sets SMTP_LOGIN_HINT and SMTP_PASSWORD_HINT for the questions. A login the service always
# uses (SendGrid's "apikey", Resend's "resend") is filled in too. The port and encryption
# become 587 and STARTTLS when the server changes; on the same server they're kept.
email_provider_settings() {  # email_provider_settings PROVIDER
    local provider="$1" region old_host="${SMTP_HOST:-}"
    SMTP_LOGIN_HINT="SMTP login (empty if the server needs none)"
    SMTP_PASSWORD_HINT="Password (hidden as you type)"
    [ "$provider" = other ] && return 0
    case "$provider" in
        brevo)
            SMTP_HOST=smtp-relay.brevo.com
            echo "Brevo shows the login and the SMTP key under SMTP & API > SMTP. Use an SMTP key,"
            echo "not an API key: an API key is for text messages, asked later if Events are on."
            SMTP_LOGIN_HINT="SMTP login (from Brevo's SMTP page, often like 1a2b3c@smtp-brevo.com)"
            SMTP_PASSWORD_HINT="SMTP key, not the API key (hidden as you type)" ;;
        postmark)
            SMTP_HOST=smtp.postmarkapp.com
            echo "Postmark uses the Server API token (Servers > your server > API Tokens) as both"
            echo "the login and the password."
            SMTP_LOGIN_HINT="Server API token"
            SMTP_PASSWORD_HINT="The same Server API token (hidden as you type)" ;;
        sendgrid)
            SMTP_HOST=smtp.sendgrid.net
            echo "SendGrid's login is the word apikey; the password is an API key that may send mail."
            SMTP_USERNAME=apikey
            SMTP_LOGIN_HINT="SMTP login (always apikey)"
            SMTP_PASSWORD_HINT="SendGrid API key (hidden as you type)" ;;
        mailgun)
            [ "${SMTP_HOST:-}" = smtp.eu.mailgun.org ] || SMTP_HOST=smtp.mailgun.org
            choose SMTP_HOST "Mailgun region" "smtp.mailgun.org|US" "smtp.eu.mailgun.org|EU"
            echo "Mailgun's SMTP login and password are under Sending > Domain settings > SMTP credentials."
            SMTP_LOGIN_HINT="SMTP login (like postmaster@mg.example.org)"
            SMTP_PASSWORD_HINT="SMTP password (hidden as you type)" ;;
        ses)
            region="${SMTP_HOST#email-smtp.}"; region="${region%.amazonaws.com}"
            [ "$region" != "${SMTP_HOST:-}" ] && [ -n "$region" ] || region=us-east-1
            ask region "AWS region of your Amazon SES account" "$region"
            SMTP_HOST="email-smtp.${region}.amazonaws.com"
            echo "Amazon SES needs SMTP credentials (SES > SMTP settings > Create SMTP credentials),"
            echo "not an AWS access key."
            SMTP_LOGIN_HINT="SMTP user name"
            SMTP_PASSWORD_HINT="SMTP password (hidden as you type)" ;;
        resend)
            SMTP_HOST=smtp.resend.com
            echo "Resend's login is the word resend; the password is an API key that may send mail."
            SMTP_USERNAME=resend
            SMTP_LOGIN_HINT="SMTP login (always resend)"
            SMTP_PASSWORD_HINT="Resend API key (hidden as you type)" ;;
        google)
            SMTP_HOST=smtp.gmail.com
            echo "Google needs an app password (Google Account > Security > App passwords), which"
            echo "needs 2-Step Verification. Google limits how many messages an account may send a day."
            SMTP_LOGIN_HINT="Google address (you@example.org)"
            SMTP_PASSWORD_HINT="App password, not the account's password (hidden as you type)" ;;
    esac
    if [ "$SMTP_HOST" != "$old_host" ] || [ -z "${SMTP_PORT:-}" ]; then
        SMTP_PORT=587; SMTP_TLS=starttls
    fi
}

configure_smtp() {
    while true; do
        step "Email (optional)"
        echo "Used for invitations and password resets. Without it, admins hand out temporary passwords."
        local use=n; [ -n "${SMTP_HOST:-}" ] && use=y
        if ! yes_no "Set up outgoing email (SMTP)?" "$use"; then
            SMTP_HOST=""; SMTP_USERNAME=""; SMTP_PASSWORD=""; SMTP_FROM=""
            return
        fi
        local provider previous
        provider="$(email_provider_for "${SMTP_HOST:-}")"; previous="$provider"
        [ -n "${SMTP_HOST:-}" ] || provider=brevo
        choose provider "Email service" \
            "brevo|Brevo" "postmark|Postmark" "sendgrid|SendGrid" "mailgun|Mailgun" \
            "ses|Amazon SES" "resend|Resend" "google|Google Workspace or Gmail" \
            "other|Another SMTP server"
        # Another service's login and password mean nothing to this one.
        if [ -n "${SMTP_HOST:-}" ] && [ "$provider" != "$previous" ]; then
            SMTP_USERNAME=""; SMTP_PASSWORD=""
            [ "$provider" = other ] && SMTP_HOST=""
        fi
        email_provider_settings "$provider"
        if [ "$provider" = other ]; then
            ask SMTP_HOST "SMTP server" "${SMTP_HOST:-}"
            ask SMTP_PORT "Port (587 = STARTTLS, 465 = TLS)" "${SMTP_PORT:-587}"
            local tls_default=starttls; [ "$SMTP_PORT" = 465 ] && tls_default=tls
            SMTP_TLS="${SMTP_TLS:-$tls_default}"
            choose SMTP_TLS "Encryption" "starttls|STARTTLS (usually port 587)" "tls|TLS (usually port 465)" "none|None (local relay only)"
        else
            info "Server: ${SMTP_HOST}, port ${SMTP_PORT}, ${SMTP_TLS:-starttls}"
        fi
        case "$provider" in
            sendgrid|resend) ;;
            *) ask SMTP_USERNAME "$SMTP_LOGIN_HINT" "${SMTP_USERNAME:-}" ;;
        esac
        if [ -n "$SMTP_USERNAME" ]; then
            ask_secret SMTP_PASSWORD "$SMTP_PASSWORD_HINT"
            if [ -z "${SMTP_PASSWORD:-}" ]; then
                [ "$INTERACTIVE" = true ] || die "SMTP_USERNAME is set, so SMTP_PASSWORD is needed too (for Brevo, an SMTP key)"
                warn "A login needs its password: ${SMTP_PASSWORD_HINT% (hidden as you type)}."
                continue
            fi
        else
            [ "$provider" = other ] || {
                [ "$INTERACTIVE" = true ] || die "$provider's email needs SMTP_USERNAME and SMTP_PASSWORD"
                warn "This service needs a login."
                continue
            }
            SMTP_PASSWORD=""
        fi
        ask SMTP_FROM "From address (e.g. Acme Media <dam@example.org>)" "${SMTP_FROM:-}"
        [ -n "$SMTP_HOST" ] && [ -n "$SMTP_FROM" ] || die "SMTP needs a server and a From address"
        local to="$TEST_EMAIL"
        if [ "$RUN_TESTS" = true ]; then
            ask to "Send a test email to" "$to"
            [ -n "$to" ] || { warn "No address; skipping the email test."; return; }
        fi
        test_integration smtp -e "TO=$to" && return
    done
}

# A whole number, asked again until it is one (or the installer stops, when not interactive).
ask_number() {  # ask_number VAR "Question" default minimum
    local var="$1" question="$2" default="$3" min="$4" value
    while true; do
        value="${!var:-$default}"
        ask value "$question" "$value"
        case "$value" in
            ''|*[!0-9]*) ;;
            *) if [ "$value" -ge "$min" ]; then printf -v "$var" '%s' "$value"; return; fi ;;
        esac
        [ "$INTERACTIVE" = true ] || die "$var must be a whole number, at least $min"
        warn "Enter a whole number, at least $min."
        printf -v "$var" '%s' ""
    done
}

# Events: guests without an account send photos and videos, which are reviewed before they
# join the library. Off unless turned on here.
configure_events() {
    step "Events (optional)"
    echo "Guests without an account send photos and videos to an event from their phone's"
    echo "browser, and Owners, Admins and Editors review them before they join the library."
    echo "Guests confirm their email address or mobile number with a code, so Events need email,"
    echo "text messages, or both. Publishing an event also needs a public HTTPS address."
    local use=n; [ "${EVENTS_ENABLED:-false}" = true ] && use=y
    if ! yes_no "Turn on Events?" "$use"; then
        EVENTS_ENABLED=false
        return
    fi
    EVENTS_ENABLED=true
    ask_number EVENT_CONTACT_RETENTION_DAYS "Days to keep guests' email addresses and mobile numbers after an event closes" 30 0
    ask_number EVENT_MIN_FREE_GB "Refuse guests' files while less than this much disk space would be left, in GB" 10 1
    ask_number EVENT_CODES_PER_DAY "Most confirmation codes to send in a day, for all events together" 1000 1
    configure_texts
    if [ -z "${SMTP_HOST:-}" ] && [ -z "${SMS_PROVIDER:-}" ]; then
        warn "Guests can't get a code yet: set up email or text messages too."
    fi
}

# Text messages send Events' confirmation codes. Asked only while Events are on.
configure_texts() {
    [ "${EVENTS_ENABLED:-false}" = true ] || return 0
    while true; do
        step "Text messages (optional)"
        echo "Events can text guests a code that confirms their mobile number. Without texts, guests"
        echo "confirm their email address instead (if email is set up). You need an account with a"
        echo "text provider and a number allowed to send texts: see"
        echo "DOCUMENTATION/01-INSTALL/text-messages.md."
        local provider="${SMS_PROVIDER:-none}" offered=false
        if [ "$INTERACTIVE" = true ] && [ -z "${SMS_PROVIDER:-}" ] && [ "$(email_provider_for "${SMTP_HOST:-}")" = brevo ]; then
            # The email's Brevo account can send texts too, with an API key of the same account.
            echo "Email goes through Brevo, which can send the texts too."
            yes_no "Send text messages through Brevo too?" y && { provider=brevo; offered=true; }
        fi
        [ "$offered" = true ] || \
            choose provider "Text provider" "none|Off" "telnyx|Telnyx" "twilio|Twilio" "plivo|Plivo" "brevo|Brevo"
        if [ "$provider" = none ]; then
            SMS_PROVIDER=""; SMS_FROM=""; SMS_ACCOUNT_ID=""; SMS_API_KEY=""; SMS_API_SECRET=""
            return
        fi
        # Another provider's keys mean nothing to this one.
        [ "$provider" != "${SMS_PROVIDER:-}" ] && { SMS_ACCOUNT_ID=""; SMS_API_KEY=""; SMS_API_SECRET=""; }
        SMS_PROVIDER="$provider"
        case "$provider" in
            telnyx)
                ask SMS_FROM "Sending number, with the country code (e.g. +15551234567)" "${SMS_FROM:-}"
                SMS_ACCOUNT_ID=""; SMS_API_KEY=""
                ask_secret SMS_API_SECRET "Telnyx API key" ;;
            twilio)
                ask SMS_FROM "Sending number (e.g. +15551234567) or Messaging Service SID (MG…)" "${SMS_FROM:-}"
                ask SMS_ACCOUNT_ID "Account SID (AC…)" "${SMS_ACCOUNT_ID:-}"
                ask SMS_API_KEY "API key SID (SK…)" "${SMS_API_KEY:-}"
                ask_secret SMS_API_SECRET "API key secret" ;;
            plivo)
                ask SMS_FROM "Sending number, with the country code (e.g. +15551234567)" "${SMS_FROM:-}"
                ask SMS_ACCOUNT_ID "Auth ID" "${SMS_ACCOUNT_ID:-}"
                SMS_API_KEY=""
                ask_secret SMS_API_SECRET "Auth Token" ;;
            brevo)
                echo "Texts to the US and Canada go out only from a toll-free number Brevo has approved;"
                echo "elsewhere a sender name of up to 11 letters and digits may do. Brevo's API key is"
                echo "under SMTP & API > API keys: not the SMTP key that email uses."
                ask SMS_FROM "Sender: toll-free number with the country code (e.g. +18005550100), or a name" "${SMS_FROM:-}"
                SMS_ACCOUNT_ID=""; SMS_API_KEY=""
                ask_secret SMS_API_SECRET "Brevo API key" ;;
        esac
        ask SMS_COUNTRY_CODES "Countries to text, by calling code, comma-separated (1 = US, Canada, Caribbean)" "${SMS_COUNTRY_CODES:-1}"
        local missing=""
        [ -n "${SMS_FROM:-}" ] || missing="$missing, sending number"
        case "$provider" in telnyx|brevo) ;; *) [ -n "${SMS_ACCOUNT_ID:-}" ] || missing="$missing, account ID" ;; esac
        [ "$provider" != twilio ] || [ -n "${SMS_API_KEY:-}" ] || missing="$missing, API key SID"
        [ -n "${SMS_API_SECRET:-}" ] || missing="$missing, secret"
        if [ -n "$missing" ]; then
            [ "$INTERACTIVE" = true ] || die "Text messages need these settings too: ${missing#, }"
            warn "Still needed: ${missing#, }"
            continue
        fi
        local to="$TEST_MOBILE"
        if [ "$RUN_TESTS" = true ]; then
            ask to "Send a test text to (a mobile number with the country code; Enter to skip)" "$to"
        fi
        test_integration sms -e "TO=$to" && return
    done
}

configure_ai() {
    while true; do
        step "AI auto-tagging (optional)"
        echo "Suggests tags for new images. Images are sent to the provider you choose; with a"
        echo "local model (Ollama, LM Studio, vLLM) they never leave your network."
        local provider="${DAM_AI_PROVIDER:-none}"
        choose provider "AI provider" \
            "none|Off" \
            "anthropic|Anthropic Claude" \
            "openai|OpenAI" \
            "openai_compatible|OpenAI-compatible server (Ollama, LM Studio, vLLM, OpenRouter…)"
        if [ "$provider" = none ]; then
            DAM_AI_PROVIDER=""; DAM_AI_API_KEY=""; DAM_AI_MODEL=""; DAM_AI_BASE_URL=""
            return
        fi
        [ "$provider" != "${DAM_AI_PROVIDER:-}" ] && { DAM_AI_MODEL=""; DAM_AI_BASE_URL=""; }
        DAM_AI_PROVIDER="$provider"
        case "$provider" in
            anthropic)
                ask_secret DAM_AI_API_KEY "Anthropic API key"
                ask DAM_AI_MODEL "Model (empty = claude-opus-5-5; claude-haiku-5-5 is cheaper)" "${DAM_AI_MODEL:-}"
                DAM_AI_BASE_URL="" ;;
            openai)
                ask_secret DAM_AI_API_KEY "OpenAI API key"
                ask DAM_AI_MODEL "Model (empty = gpt-4o)" "${DAM_AI_MODEL:-}"
                DAM_AI_BASE_URL="" ;;
            openai_compatible)
                echo "Use an address the server can reach (not localhost — that's the container)."
                ask DAM_AI_BASE_URL "Base URL (e.g. http://192.168.1.20:11434/v1)" "${DAM_AI_BASE_URL:-}"
                ask DAM_AI_MODEL "Vision model name (e.g. llava, qwen2.5vl)" "${DAM_AI_MODEL:-}"
                ask_secret DAM_AI_API_KEY "API key (Enter if none)" ;;
        esac
        test_integration ai && return
    done
}

configure_faces() {
    while true; do
        step "Face detection (optional)"
        echo "Finds and names people in photos using AWS Rekognition (paid; photos are sent to AWS)."
        local use=n; [ "${DAM_FACE_DETECTION_ENABLED:-false}" = true ] && use=y
        if ! yes_no "Turn on face detection?" "$use"; then
            DAM_FACE_DETECTION_ENABLED=false; AWS_ACCESS_KEY_ID=""; AWS_SECRET_ACCESS_KEY=""
            return
        fi
        DAM_FACE_DETECTION_ENABLED=true
        ask AWS_REGION "AWS region" "${AWS_REGION:-us-east-1}"
        ask AWS_ACCESS_KEY_ID "AWS access key ID" "${AWS_ACCESS_KEY_ID:-}"
        ask_secret AWS_SECRET_ACCESS_KEY "AWS secret access key"
        test_integration faces && return
    done
}

# ---------------------------------------------------------------------------------------
# Backups: to a folder on this server (BACKUP_HOST_PATH, mounted at /backups), with the
# settings in each backup encrypted with BACKUP_PASSPHRASE.
# ---------------------------------------------------------------------------------------
MIN_PASSPHRASE=12
# Settings that describe this server rather than the library: a restore keeps this
# server's own (its address, ports, folders, database password and tuning, and its backups:
# the folder, passphrase and off-site bucket it was set up with).
SERVER_KEYS="APP_VERSION APP_URL CADDY_SITE_ADDRESS CADDY_EXTRA_NAMES CADDY_DEFAULT_SNI CADDY_TLS RAILS_DISABLE_SSL HTTP_PORT HTTPS_PORT
CLOUDFLARE_ORIGIN_CERT CLOUDFLARE_ORIGIN_KEY DROP_ADDRESS DROP_SITE TUNNEL_CONNECTOR
BONJOUR BONJOUR_NAME BONJOUR_INSTANCE COMPOSE_PROFILES SERVER_HELPER POSTGRES_PASSWORD
STORAGE_HOST_PATH WATCHED_MOUNTS WATCHED_FOLDER_KEEP_ORIGINALS BACKUP_HOST_PATH BACKUP_PASSPHRASE
BACKUP_OFFSITE_ENDPOINT BACKUP_OFFSITE_REGION BACKUP_OFFSITE_BUCKET BACKUP_OFFSITE_PREFIX
BACKUP_OFFSITE_ACCESS_KEY_ID BACKUP_OFFSITE_SECRET_ACCESS_KEY BACKUP_OFFSITE_FORCE_PATH_STYLE
WEB_CONCURRENCY RAILS_MAX_THREADS JOB_CONCURRENCY"
# Where the library's files are kept. A restore with --migrate-storage keeps this server's
# (STORAGE_HOST_PATH, the folder, is in SERVER_KEYS already).
STORAGE_KEYS="STORAGE_PROVIDER S3_ENDPOINT S3_REGION S3_BUCKET S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY S3_FORCE_PATH_STYLE
S3_PUBLIC_ENDPOINT S3_DIRECT_UPLOADS"

# What happens when the passphrase is lost. Shown whenever a passphrase is chosen.
passphrase_warning() {
    echo ""
    echo -e "${YELLOW}${BOLD}  ! Store the backup passphrase somewhere safe, away from this server:${NC}"
    echo -e "${YELLOW}    in a password manager, or written down and kept somewhere safe.${NC}"
    echo -e "${YELLOW}  ! If you forget it, the settings saved in your backups can't be opened: not by you,${NC}"
    echo -e "${YELLOW}    not by anyone, D-cubby support included. There is no reset and no way to recover it.${NC}"
    echo -e "${YELLOW}  ! Your library (database and files) could still be restored without it, but email,${NC}"
    echo -e "${YELLOW}    storage, AI and license settings would have to be entered again.${NC}"
    echo ""
}

# 24 random hex digits in groups of four (96 bits).
generate_passphrase() { openssl rand -hex 12 | sed -e 's/\(....\)/\1-/g' -e 's/-$//'; }

passphrase_problem() {
    if [ ${#1} -lt $MIN_PASSPHRASE ]; then echo "Use at least $MIN_PASSPHRASE characters."
    else case "$1" in *"'"*) echo "The passphrase can't contain a single quote (')." ;; esac; fi
}

# Sets BACKUP_PASSPHRASE: typed twice, or made here and typed back, and only once the user
# says they've stored it.
ask_backup_passphrase() {
    echo ""
    echo -e "${BOLD}Backup passphrase${NC}"
    echo "Each backup includes D-cubby's settings (.env: passwords, keys and your license),"
    echo "encrypted with a passphrase you choose now. The library in a backup (database and"
    echo "files) isn't encrypted, so keep the backup folder private."
    passphrase_warning
    if [ -n "${BACKUP_PASSPHRASE:-}" ]; then
        yes_no "Keep the current backup passphrase?" y && return 0
        warn "Backups made before keep the passphrase they were made with. Keep a record of the"
        warn "current one too, or the settings in those backups can't be opened."
    fi
    local first second problem
    while true; do
        read -r -s -p "$(echo -e "${BOLD}Choose a backup passphrase${NC} ${DIM}(at least $MIN_PASSPHRASE characters; Enter to have one made for you)${NC}: ")" first
        echo ""
        if [ -z "$first" ]; then
            first="$(generate_passphrase)"
            echo ""
            echo -e "  Your backup passphrase:  ${BOLD}${first}${NC}"
            echo ""
            echo "  Save it now, in a password manager or on paper. It won't be shown again."
            read -r -p "$(echo -e "${BOLD}Type it back to confirm you've saved it${NC}: ")" second
            [ "$second" = "$first" ] || { warn "That doesn't match. Let's start again."; continue; }
        else
            problem="$(passphrase_problem "$first")"
            [ -z "$problem" ] || { warn "$problem"; continue; }
            read -r -s -p "$(echo -e "${BOLD}Type it again${NC}: ")" second
            echo ""
            [ "$second" = "$first" ] || { warn "The two don't match. Let's start again."; continue; }
        fi
        until yes_no "Have you stored the passphrase somewhere safe, away from this server?" n; do
            warn "Store it now. Without it, the settings in your backups can't be opened, and there's no reset."
        done
        BACKUP_PASSPHRASE="$first"
        ok "Backup passphrase set."
        return 0
    done
}

# same_disk A B — true when both paths are on the same file system.
same_disk() {
    local a b
    a="$(df -P "$1" 2>/dev/null | awk 'NR == 2 { print $1 }')"
    b="$(df -P "$2" 2>/dev/null | awk 'NR == 2 { print $1 }')"
    [ -n "$a" ] && [ "$a" = "$b" ]
}

# paths_overlap A B — true when A is B, or one is inside the other.
paths_overlap() {
    local a="${1%/}/" b="${2%/}/"
    [ "$a" = "$b" ] || [ "${a#"$b"}" != "$a" ] || [ "${b#"$a"}" != "$b" ]
}

configure_backups() {
    step "Backups (recommended)"
    echo "D-cubby can back up its database, stored files and settings to a folder on this server:"
    echo "a second disk, a USB drive, or a network share (NAS) mounted here. Use a different disk"
    echo "from D-cubby's own, so that one failed disk can't take both."
    if [ "$MODE" != backups ]; then
        echo "You can set this up or change it later with: $(cli_hint backups)"
    fi
    keep_backup_settings && return 0
    local use=n backup_folder
    if [ -n "${BACKUP_HOST_PATH:-}" ] || [ "$MODE" = backups ]; then use=y; fi
    if [ "$INTERACTIVE" = true ]; then
        if ! yes_no "Back up to a folder on this server?" "$use"; then
            BACKUP_HOST_PATH=""
            clear_offsite
            return 0
        fi
        while true; do
            # Not "path": pick_folder has a local of that name, which would hide the answer.
            backup_folder="${BACKUP_HOST_PATH:-}"
            pick_folder backup_folder "Which disk should hold the backups?" create d-cubby-backups "$(storage_folder_owner)"
            if [ -n "${STORAGE_HOST_PATH:-}" ] && paths_overlap "$backup_folder" "$STORAGE_HOST_PATH"; then
                warn "Can't use $backup_folder: it overlaps $STORAGE_HOST_PATH, where D-cubby keeps its files."
                continue
            fi
            if same_disk "$backup_folder" "$ROOT" || { [ -n "${STORAGE_HOST_PATH:-}" ] && same_disk "$backup_folder" "$STORAGE_HOST_PATH"; }; then
                warn "$backup_folder is on the same disk as D-cubby (its database or files): if that disk"
                warn "fails, the backups go with it. A second disk, USB drive or NAS share is safer."
                yes_no "Use it anyway?" n || continue
            fi
            BACKUP_HOST_PATH="$backup_folder"
            prepare_backup_folder
            # Checked before the passphrase is chosen, with a stand-in one, so a folder that
            # doesn't work doesn't mean choosing the passphrase again.
            test_integration backups -v "$BACKUP_HOST_PATH:/backups" -e BACKUP_PATH=/backups \
                -e BACKUP_PASSPHRASE=folder-check-only && break
        done
        ask_backup_passphrase
    else
        if [ -z "${BACKUP_HOST_PATH:-}" ]; then
            [ -z "${BACKUP_OFFSITE_BUCKET:-}" ] || die "BACKUP_OFFSITE_BUCKET needs BACKUP_HOST_PATH: each backup is made in a folder on this server, then copied off-site"
            return 0
        fi
        check_backup_settings
    fi
    ok "Backups: $BACKUP_HOST_PATH"
    configure_offsite
}

# Reconfiguring a server whose backups are already set up: shows them and offers to keep
# them as they are. True when kept (after checking the folder and the off-site bucket still
# work), false to go through the backup questions.
keep_backup_settings() {
    [ "$INTERACTIVE" = true ] && [ "$MODE" != backups ] && [ "$MODE" != backup-offsite ] && [ "$SPECIFY" != true ] || return 1
    [ -n "${BACKUP_HOST_PATH:-}" ] && [ -n "${BACKUP_PASSPHRASE:-}" ] || return 1
    echo "Currently set up:"
    echo "  Folder:         $BACKUP_HOST_PATH"
    if [ -n "${BACKUP_OFFSITE_BUCKET:-}" ]; then
        echo "  Off-site copy:  $(offsite_location)"
    else
        echo "  Off-site copy:  none"
    fi
    echo "  Passphrase:     set (not shown)"
    yes_no "Keep these backup settings?" y || return 1
    check_backup_settings
    ok "Backups: $BACKUP_HOST_PATH"
    if [ -n "${BACKUP_OFFSITE_BUCKET:-}" ]; then
        check_offsite_settings
        ok "Off-site copy: $(offsite_location)"
    fi
    return 0
}

# Checks the backup settings in .env, without asking: the folder, the passphrase, and a test
# backup into the folder.
check_backup_settings() {
    case "$BACKUP_HOST_PATH" in /*) ;; *) die "BACKUP_HOST_PATH must be a full path starting with /, for example $(example_folder d-cubby-backups)" ;; esac
    [ -n "${BACKUP_PASSPHRASE:-}" ] || die "BACKUP_HOST_PATH needs BACKUP_PASSPHRASE (at least $MIN_PASSPHRASE characters)"
    local problem; problem="$(passphrase_problem "$BACKUP_PASSPHRASE")"
    [ -z "$problem" ] || die "BACKUP_PASSPHRASE: $problem"
    prepare_backup_folder
    [ "$INTERACTIVE" = true ] || passphrase_warning
    test_integration backups -v "$BACKUP_HOST_PATH:/backups" -e BACKUP_PATH=/backups
}

# Every backup setting, to tell whether setting up changed anything.
backup_settings() {
    local key
    for key in BACKUP_HOST_PATH BACKUP_PASSPHRASE BACKUP_OFFSITE_ENDPOINT BACKUP_OFFSITE_REGION BACKUP_OFFSITE_BUCKET \
        BACKUP_OFFSITE_PREFIX BACKUP_OFFSITE_ACCESS_KEY_ID BACKUP_OFFSITE_SECRET_ACCESS_KEY BACKUP_OFFSITE_FORCE_PATH_STYLE; do
        printf '%s|' "${!key:-}"
    done
}

clear_offsite() {
    BACKUP_OFFSITE_ENDPOINT=""; BACKUP_OFFSITE_REGION=""; BACKUP_OFFSITE_BUCKET=""; BACKUP_OFFSITE_PREFIX=""
    BACKUP_OFFSITE_ACCESS_KEY_ID=""; BACKUP_OFFSITE_SECRET_ACCESS_KEY=""; BACKUP_OFFSITE_FORCE_PATH_STYLE=""
}

# Where off-site copies go, for people (no keys).
offsite_location() {
    local host="${BACKUP_OFFSITE_ENDPOINT:-AWS S3}"
    host="$(without_credentials "$host")"; host="${host#*://}"; host="${host%%/*}"
    echo "$host: $BACKUP_OFFSITE_BUCKET/${BACKUP_OFFSITE_PREFIX:-d-cubby}"
}

# The off-site copy: after each backup is made in the folder, it's copied to one
# S3-compatible bucket (BACKUP_OFFSITE_*). Only new files are sent each time.
configure_offsite() {
    step "Off-site copy (recommended)"
    echo "A backup on this server doesn't survive a fire, a flood or a theft. D-cubby can also copy"
    echo "each backup to an S3-compatible bucket somewhere else: AWS S3, Cloudflare R2, Backblaze B2,"
    echo "Wasabi, or your own MinIO or Garage at another site. After the first copy, only new files"
    echo "are sent. The bucket keeps as many backups as the folder (Settings → Backups)."
    echo "As in the folder, the database and files are stored as they are (only the settings are"
    echo "encrypted), so use a private bucket, and a key that can reach only that bucket."
    if [ "$MODE" != backup-offsite ]; then
        echo "You can set this up or change it later with: $(cli_hint backup-offsite)"
    fi
    local use=n
    if [ -n "${BACKUP_OFFSITE_BUCKET:-}" ] || [ "$MODE" = backup-offsite ]; then use=y; fi
    if [ "$INTERACTIVE" = true ]; then
        if ! yes_no "Copy each backup off-site?" "$use"; then
            clear_offsite
            return 0
        fi
        while true; do
            ask BACKUP_OFFSITE_ENDPOINT "Endpoint URL (empty for AWS S3; R2: https://<account>.r2.cloudflarestorage.com)" "${BACKUP_OFFSITE_ENDPOINT:-}"
            ask BACKUP_OFFSITE_REGION "Region (R2: auto)" "${BACKUP_OFFSITE_REGION:-us-east-1}"
            ask BACKUP_OFFSITE_BUCKET "Bucket (create it first)" "${BACKUP_OFFSITE_BUCKET:-}"
            ask BACKUP_OFFSITE_PREFIX "Folder in the bucket" "${BACKUP_OFFSITE_PREFIX:-d-cubby}"
            ask BACKUP_OFFSITE_ACCESS_KEY_ID "Access key ID" "${BACKUP_OFFSITE_ACCESS_KEY_ID:-}"
            ask_secret BACKUP_OFFSITE_SECRET_ACCESS_KEY "Secret access key"
            if [ -z "$BACKUP_OFFSITE_BUCKET" ] || [ -z "$BACKUP_OFFSITE_ACCESS_KEY_ID" ] || [ -z "${BACKUP_OFFSITE_SECRET_ACCESS_KEY:-}" ]; then
                warn "The off-site copy needs a bucket, an access key ID and a secret access key."
                continue
            fi
            if [ "${STORAGE_PROVIDER:-local}" = s3 ] && [ "$BACKUP_OFFSITE_BUCKET" = "${S3_BUCKET:-}" ] && [ "$BACKUP_OFFSITE_ENDPOINT" = "${S3_ENDPOINT:-}" ]; then
                warn "That's the bucket D-cubby stores its files in: a problem with it would take the backups too."
                yes_no "Use it anyway?" n || continue
            fi
            BACKUP_OFFSITE_FORCE_PATH_STYLE=""  # worked out again for this endpoint
            offsite_path_style
            test_integration offsite && break
        done
    else
        [ -n "${BACKUP_OFFSITE_BUCKET:-}" ] || { clear_offsite; return 0; }
        check_offsite_settings
    fi
    ok "Off-site copy: $(offsite_location)"
}

# Checks the off-site settings in .env, without asking, by writing to the bucket.
check_offsite_settings() {
    [ -n "${BACKUP_OFFSITE_ACCESS_KEY_ID:-}" ] && [ -n "${BACKUP_OFFSITE_SECRET_ACCESS_KEY:-}" ] || \
        die "BACKUP_OFFSITE_BUCKET needs BACKUP_OFFSITE_ACCESS_KEY_ID and BACKUP_OFFSITE_SECRET_ACCESS_KEY"
    BACKUP_OFFSITE_PREFIX="${BACKUP_OFFSITE_PREFIX:-d-cubby}"
    BACKUP_OFFSITE_REGION="${BACKUP_OFFSITE_REGION:-us-east-1}"
    offsite_path_style
    test_integration offsite
}

# Path-style addressing for most non-AWS services (an endpoint is set), unless chosen in .env.
offsite_path_style() {
    if [ -z "${BACKUP_OFFSITE_FORCE_PATH_STYLE:-}" ]; then
        if [ -n "${BACKUP_OFFSITE_ENDPOINT:-}" ]; then BACKUP_OFFSITE_FORCE_PATH_STYLE=true; else BACKUP_OFFSITE_FORCE_PATH_STYLE=false; fi
    fi
}

# Creates the backup folder and, on Linux, hands it to the app's uid (1000) so it can write
# there. On macOS, Docker Desktop and OrbStack map files to the signed-in user.
prepare_backup_folder() {
    mkdir -p "$BACKUP_HOST_PATH" 2>/dev/null || die "couldn't create $BACKUP_HOST_PATH (run as a user who can, or create it first)"
    if [ "$(uname -s)" = Darwin ] && [ "$(id -u)" != 0 ]; then
        :
    elif [ "$(stat -c %u "$BACKUP_HOST_PATH" 2>/dev/null)" != 1000 ]; then
        chown 1000:1000 "$BACKUP_HOST_PATH" 2>/dev/null || \
            warn "Couldn't hand $BACKUP_HOST_PATH to uid 1000. If backups fail, run: sudo chown -R 1000:1000 $BACKUP_HOST_PATH"
    fi
}

# Compose's progress lines for one-off containers, dropped from stderr. (grep finding
# nothing to print isn't a failure.)
drop_compose_noise() { grep -v -e "^ *Container " -e "^ *Network " >&2 || true; }

api_running() { [ -n "$(dc "$ENV_FILE" ps -q --status running api 2>/dev/null)" ]; }

make_backup() {
    [ -n "${BACKUP_HOST_PATH:-}" ] || die "Backups aren't set up. Run: $(cli_hint backups)"
    api_running || die "D-cubby isn't running, so it can't make a backup. Start it with: $(cli_hint start)"
    step "Backing up D-cubby to $BACKUP_HOST_PATH"
    if ! dc "$ENV_FILE" exec -T -e RAILS_LOG_LEVEL=warn api bin/rails d_cubby:backup:run; then
        die "The backup failed (see above)."
    fi
}

# The backup folder to read: --from, else this server's.
backup_dir() {
    local dir="${FROM_OPT:-${BACKUP_HOST_PATH:-}}"
    [ -n "$dir" ] || die "Backups aren't set up on this server. Name the backup folder with --from DIR."
    [ -d "$dir" ] || die "$dir isn't a folder on this server (is the disk attached?)"
    (cd "$dir" && pwd)
}

# backup_tool DIR COMMAND [ARGS] — bin/backup-tool in a one-off container, with the backup
# folder DIR mounted read-only. Compose's own progress lines are dropped.
backup_tool() {
    local dir="$1" command="$2"; shift 2
    dc "$ENV_FILE" run --rm --no-deps -T -v "$dir:/restore:ro" api bin/backup-tool "$command" /restore "$@" \
        2> >(drop_compose_noise)
}

# offsite_task TASK [docker args] — bin/rails d_cubby:backup:offsite:TASK in a one-off
# container, with the off-site settings from .env.
offsite_task() {
    local task="$1"; shift
    [ -n "${BACKUP_OFFSITE_BUCKET:-}" ] || die "There's no off-site copy set up on this server. Set it up with: $(cli_hint backup-offsite)"
    dc "$ENV_FILE" run --rm --no-deps -T -e RAILS_LOG_LEVEL=warn "$@" api bin/rails "d_cubby:backup:offsite:$task" \
        2> >(drop_compose_noise)
}

list_backups() {
    local dir lines id created version assets files bytes where
    if [ "$JSON" = true ]; then
        if [ "$OFFSITE" = true ]; then
            where="$(offsite_location)"
            lines="$(offsite_task list -e FORMAT=json)" || die "Couldn't list the backups in $where."
        else
            dir="$(backup_dir)"
            where="$dir"
            lines="$(backup_tool "$dir" list-json)" || die "Couldn't read the backups in $dir."
        fi
        printf '{"location":%s,"backups":%s}\n' "$(json_string "$where")" "$lines"
        return 0
    fi
    if [ "$OFFSITE" = true ]; then
        where="$(offsite_location)"
        lines="$(offsite_task list)" || die "Couldn't list the backups in $where."
    else
        dir="$(backup_dir)"
        where="$dir"
        lines="$(backup_tool "$dir" list)" || die "Couldn't read the backups in $dir."
    fi
    if [ -z "$lines" ]; then
        ok "There are no backups in $where yet."
        if [ -n "${BACKUP_HOST_PATH:-}" ]; then echo "Make one with: $(cli_hint backup)"; fi
        return 0
    fi
    echo -e "${BOLD}Backups in $where${NC} (newest first)"
    printf "  %-17s %-20s %-12s %8s %10s\n" BACKUP "MADE (UTC)" VERSION ASSETS SIZE
    while IFS=$'\t' read -r id created version assets files bytes; do
        created="${created%Z}"
        printf "  %-17s %-20s %-12s %8s %10s\n" "$id" "${created/T/ }" "$version" "$assets" "$(human_kb $(( ${bytes:-0} / 1024 )))"
    done <<< "$lines"
    local hint
    if [ -n "${DCUBBY_CLI:-}" ]; then hint="$(cli_hint restore) BACKUP"; else hint="$(cli_hint restore) --backup-id BACKUP"; fi
    if [ "$OFFSITE" = true ]; then hint="$hint --offsite"
    elif [ -n "$FROM_OPT" ]; then hint="$hint --from $dir"; fi
    echo ""
    echo "Restore one with: $hint"
}

# --show-backup --json: one backup, and this server's storage; with RESTORE_PASSPHRASE, also
# where the backup's settings keep the files. Exits 2 when the passphrase doesn't open them.
show_backup() {
    local dir out status=0 id="${BACKUP_ID_OPT:-latest}"
    if [ "$OFFSITE" = true ]; then
        if [ -n "${RESTORE_PASSPHRASE:-}" ]; then
            out="$(printf '%s\n' "$RESTORE_PASSPHRASE" | offsite_task show -e BACKUP_ID="$id")" || status=$?
        else
            out="$(offsite_task show -e BACKUP_ID="$id" < /dev/null)" || status=$?
        fi
    else
        dir="$(backup_dir)"
        if [ -n "${RESTORE_PASSPHRASE:-}" ]; then
            out="$(printf '%s\n' "$RESTORE_PASSPHRASE" | backup_tool "$dir" show-json "$id")" || status=$?
        else
            out="$(backup_tool "$dir" show-json "$id" < /dev/null)" || status=$?
        fi
    fi
    [ $status -ne 2 ] || exit 2
    [ $status -eq 0 ] || die "Couldn't read backup $id. See: $(cli_hint list-backups)"
    printf '%s\n' "$out"
}

# decrypt_settings DIR ID FILE — writes the backup's settings to FILE, asking for the backup
# passphrase (up to three tries). Returns 1 when it can't be opened and the user chooses to
# restore the library without the settings.
decrypt_settings() {
    local dir="$1" id="$2" file="$3" tries=0 passphrase status
    while [ $tries -lt 3 ]; do
        if [ "$INTERACTIVE" = true ]; then
            read -r -s -p "$(echo -e "${BOLD}Backup passphrase${NC}: ")" passphrase
            echo ""
        else
            passphrase="${RESTORE_PASSPHRASE:-}"
            [ -n "$passphrase" ] || die "--with-settings needs the backup passphrase in RESTORE_PASSPHRASE (non-interactive mode). Nothing changed."
        fi
        status=0
        printf '%s\n' "$passphrase" | backup_tool "$dir" decrypt-settings "$id" > "$file" || status=$?
        [ $status -eq 0 ] && return 0
        [ $status -eq 2 ] || die "Couldn't read the settings in backup $id. Nothing changed."
        [ "$INTERACTIVE" = true ] || die "RESTORE_PASSPHRASE doesn't open the settings in backup $id. Nothing changed."
        tries=$((tries + 1))
    done
    echo ""
    warn "Without the passphrase, the settings in this backup can't be opened. There is no reset."
    warn "You can still restore the library (database and files) and keep this server's settings."
    yes_no "Restore the library without the backup's settings?" y || die "Nothing changed."
    return 1
}

# Takes the settings from FILE, except those that describe this server (SERVER_KEYS), and
# its storage too when the library moves there (--migrate-storage).
apply_restored_settings() {
    local file="$1" key saved keep="$SERVER_KEYS"
    [ "$MIGRATE_STORAGE" = true ] && keep="$keep $STORAGE_KEYS"
    for key in $keep; do printf -v "__keep_$key" '%s' "${!key:-}"; done
    load_env_file "$file"
    for key in $keep; do saved="__keep_$key"; printf -v "$key" '%s' "${!saved}"; done
}

# take_env_settings KEY... — unattended, the settings given in the environment win over
# .env (only those set there; an empty value counts). A new endpoint without its own
# path-style setting has it worked out again.
take_env_settings() {
    local key set
    [ "$INTERACTIVE" = true ] && return 0
    for key in "$@"; do
        set="__envset_$key"
        [ "${!set:-}" = 1 ] || continue
        set="__env_$key"; printf -v "$key" '%s' "${!set}"
    done
    if [ "${__envset_BACKUP_OFFSITE_ENDPOINT:-}" = 1 ] && [ "${__envset_BACKUP_OFFSITE_FORCE_PATH_STYLE:-}" != 1 ]; then
        BACKUP_OFFSITE_FORCE_PATH_STYLE=""
    fi
    if [ "${__envset_S3_ENDPOINT:-}" = 1 ] && [ "${__envset_S3_FORCE_PATH_STYLE:-}" != 1 ]; then S3_FORCE_PATH_STYLE=""; fi
    return 0
}

# JSON for programs (--json): a string, or null when empty.
json_string() {
    local s="$1"
    s="${s//\\/\\\\}"; s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"; s="${s//$'\r'/\\r}"; s="${s//$'\t'/\\t}"
    printf '"%s"' "$s"
}
json_or_null() { if [ -n "$1" ]; then json_string "$1"; else printf null; fi; }
json_bool() { if [ "$1" = true ]; then printf true; else printf false; fi; }

# --status --json: this install, for programs (the Mac app). Never a secret.
status_json() {
    local running=false edition=community backups=false offsite=false provider=local
    api_running && running=true
    [ "${OPTIONAL_GEMS:-}" = sync ] && edition=licensed
    [ -n "${BACKUP_HOST_PATH:-}" ] && [ -n "${BACKUP_PASSPHRASE:-}" ] && backups=true
    [ -n "${BACKUP_OFFSITE_BUCKET:-}" ] && offsite=true
    [ "${STORAGE_PROVIDER:-local}" = s3 ] && provider=s3
    printf '{"home":%s,"version":%s,"edition":"%s","url":%s,"running":%s,' \
        "$(json_string "$ROOT")" "$(json_or_null "${APP_VERSION:-}")" "$edition" "$(json_or_null "${APP_URL:-}")" "$running"
    printf '"storage":%s,' "$(storage_json "$provider")"
    printf '"helper":{"setting":%s,"running":%s},' "$(json_string "${SERVER_HELPER:-off}")" \
        "$(if helper_on && helper_running; then echo true; else echo false; fi)"
    printf '"backups":{"configured":%s,"folder":%s,"offsite":{"configured":%s,"location":%s}}}\n' \
        "$backups" "$(json_or_null "${BACKUP_HOST_PATH:-}")" "$offsite" \
        "$(if [ "$offsite" = true ]; then json_string "$(offsite_location)"; else printf null; fi)"
}

# Where the files are kept, field by field: a bucket's endpoint (null for AWS S3), name and
# region, or the folder on the server's disk. Without a folder of its own, local storage is a
# Docker volume: its name, and its folder where the host has one (storage_volume_path).
storage_json() {
    local endpoint="" bucket="" region="" path="" volume=""
    if [ "$1" = s3 ]; then
        endpoint="$(without_credentials "${S3_ENDPOINT:-}")"; bucket="${S3_BUCKET:-}"; region="${S3_REGION:-}"
    elif [ -n "${STORAGE_HOST_PATH:-}" ]; then path="$STORAGE_HOST_PATH"
    else volume="${PROJECT}_storage"; path="$(storage_volume_path "$volume")"; fi
    printf '{"provider":"%s","description":%s,"endpoint":%s,"bucket":%s,"region":%s,"path":%s,"volume":%s}' \
        "$1" "$(json_string "$(storage_description)")" "$(json_or_null "$endpoint")" "$(json_or_null "$bucket")" \
        "$(json_or_null "$region")" "$(json_or_null "$path")" "$(json_or_null "$volume")"
}

# A Docker volume's folder on this computer. Nothing on a Mac or with Docker Desktop, whose
# volumes are inside its virtual machine, or when Docker doesn't answer.
storage_volume_path() {
    is_macos && return 0
    case "$(docker info -f '{{.OperatingSystem}}' 2>/dev/null)" in ''|*"Docker Desktop"*) return 0 ;; esac
    docker volume inspect -f '{{.Mountpoint}}' "$1" 2>/dev/null || true
}

# A URL without the user name and password it may hold (https://key:secret@host).
without_credentials() {
    case "$1" in
        *://*@*) echo "${1%%://*}://${1##*@}" ;;
        *) echo "${1##*@}" ;;
    esac
}

# Where the files are kept, by the storage settings now loaded: "the server's disk" or
# "bucket NAME at HOST" ("bare": without the disk's folder, for another server's settings).
# storage_identity says the same for comparing two sets of settings.
storage_description() {
    local host
    if [ "${STORAGE_PROVIDER:-local}" = s3 ]; then
        host="$(without_credentials "${S3_ENDPOINT:-}")"; host="${host#*://}"; host="${host%%/*}"
        if [ -n "$host" ]; then echo "bucket ${S3_BUCKET:-?} at $host"; else echo "bucket ${S3_BUCKET:-?} on AWS S3"; fi
    else
        if [ "${1:-}" = bare ] || [ -z "${STORAGE_HOST_PATH:-}" ]; then echo "the server's disk"
        else echo "the server's disk ($STORAGE_HOST_PATH)"; fi
    fi
}
storage_identity() {
    if [ "${STORAGE_PROVIDER:-local}" = s3 ]; then echo "s3 ${S3_ENDPOINT:-} ${S3_BUCKET:-}"; else echo local; fi
}

# Decides, before anything changes, whether the restored library moves into this server's
# storage (sets MIGRATE_STORAGE), and checks that storage works when it does.
# choose_restore_storage BACKUP_PROVIDER [SETTINGS_FILE]: the kind of storage the backup's
# files were in (local or s3), and its settings when they're being restored.
choose_restore_storage() {
    local theirs="$1" settings_file="${2:-}" here there choice=backup
    here="$(storage_description)"
    if [ "$MIGRATE_STORAGE" != true ] && [ -n "$settings_file" ]; then
        # The backup's settings would bring its storage back. Ask, when it isn't this server's.
        [ "$( (load_env_file "$settings_file"; storage_identity) )" != "$(storage_identity)" ] || return 0
        [ "$INTERACTIVE" = true ] || return 0
        there="$( (load_env_file "$settings_file"; storage_description bare) )"
        echo ""
        echo "The backup's files were kept in ${there}; this server is set up to keep them in ${here}."
        choose choice "Where should the restored library keep its files?" \
            "backup|In ${there}, as before (the files stay where they are)" \
            "here|In ${here} (copies every file there from the backup)"
        [ "$choice" = here ] && MIGRATE_STORAGE=true
    elif [ "$MIGRATE_STORAGE" != true ] && [ -n "$theirs" ] && [ "$theirs" != "${STORAGE_PROVIDER:-local}" ]; then
        # Without the backup's settings, the library comes back into this server's storage;
        # files that were in another kind of storage have to move there.
        echo ""
        echo "The backup's files were kept in $( [ "$theirs" = s3 ] && echo "an S3 bucket" || echo "a server's disk" );"
        echo "this server keeps them in ${here}."
        if [ "$INTERACTIVE" = true ]; then
            yes_no "Move the library into ${here}? (copies every file there from the backup)" y || die "Nothing changed."
            MIGRATE_STORAGE=true
        else
            die "Add --migrate-storage to move the library into this server's storage. Nothing changed."
        fi
    fi
    [ "$MIGRATE_STORAGE" = true ] || return 0

    echo ""
    echo -e "${BOLD}The library moves into ${here}.${NC} Every stored file is copied there from the"
    echo "backup, and this server keeps its storage settings. The storage the files were in"
    echo "before isn't changed or emptied: once you've checked the library, empty it yourself."
    info "Testing this server's storage…"
    run_check storage || die "This server's storage doesn't work (see above). Change it with $(cli_hint reconfigure) --specify, then restore again. Nothing changed."
}

# Downloads a backup from the off-site bucket into the backup folder (or --from DIR), so
# it can be restored from there. Sets BACKUP_ID_OPT to the backup downloaded.
pull_offsite() {
    local dir id
    if [ -n "$FROM_OPT" ]; then
        mkdir -p "$FROM_OPT" 2>/dev/null || die "couldn't create $FROM_OPT"
        BACKUP_HOST_PATH="$FROM_OPT" prepare_backup_folder
    fi
    [ -n "${FROM_OPT:-${BACKUP_HOST_PATH:-}}" ] || die "Restoring from off-site downloads the backup into a folder on this server first. Set up backups ($(cli_hint backups)), or name a folder with --from DIR."
    dir="$(backup_dir)"
    step "Downloading the backup from $(offsite_location)"
    echo "Into $dir. Only the stored files that folder doesn't have are downloaded."
    id="$(offsite_task pull -v "$dir:/restore" -e PULL_INTO=/restore -e BACKUP_ID="${BACKUP_ID_OPT:-latest}")" || \
        die "Couldn't download the backup (see above). Nothing changed."
    [ -n "$id" ] || die "Couldn't download the backup. Nothing changed."
    ok "Downloaded backup $id."
    BACKUP_ID_OPT="$id"
}

restore_backup() {
    local dir details id created version assets files has_settings backup_storage with_settings=false safety=false answer settings_file=""
    local migrate_env=()
    if [ "$OFFSITE" = true ]; then pull_offsite; fi
    dir="$(backup_dir)"
    details="$(backup_tool "$dir" show "${BACKUP_ID_OPT:-latest}")" || die "Couldn't read that backup. See: $(cli_hint list-backups)"
    id="$(printf '%s\n' "$details" | sed -n 's/^ID=//p')"
    created="$(printf '%s\n' "$details" | sed -n 's/^CREATED_AT=//p')"
    version="$(printf '%s\n' "$details" | sed -n 's/^APP_VERSION=//p')"
    assets="$(printf '%s\n' "$details" | sed -n 's/^ASSETS=//p')"
    files="$(printf '%s\n' "$details" | sed -n 's/^FILES=//p')"
    has_settings="$(printf '%s\n' "$details" | sed -n 's/^SETTINGS=//p')"
    backup_storage="$(printf '%s\n' "$details" | sed -n 's/^STORAGE=//p')"

    step "Restore backup $id"
    created="${created%Z}"
    echo "  Made:     ${created/T/ } UTC, by D-cubby $version"
    echo "  Library:  $assets assets, $files stored files"
    if [ "$OFFSITE" = true ]; then echo "  From:     $(offsite_location) (downloaded to $dir)"; else echo "  From:     $dir"; fi
    # Refuses a backup this server can't read (made by a newer D-cubby, or damaged) before
    # anything is stopped.
    if ! dc "$ENV_FILE" run --rm --no-deps -T -v "$dir:/restore:ro" -e RESTORE_FROM=/restore -e BACKUP_ID="$id" \
        -e CHECK_ONLY=1 -e RAILS_LOG_LEVEL=warn api bin/rails d_cubby:backup:restore 2> >(drop_compose_noise); then
        die "Nothing changed."
    fi
    echo ""
    echo -e "${RED}${BOLD}This replaces everything in D-cubby now with the backup.${NC} Assets, collections, tags,"
    echo "users and the organization's settings go back to how they were when it was made, and"
    echo "anything added since is lost. Stored files already on this server stay; missing ones"
    echo "are copied back from the backup."

    if [ "$WITH_SETTINGS" = true ]; then
        [ "$has_settings" = yes ] || die "Backup $id has no saved settings. Nothing changed."
        with_settings=true
    elif [ "$INTERACTIVE" = true ] && [ "$has_settings" = yes ]; then
        echo ""
        echo "The backup also holds D-cubby's settings, encrypted with the backup passphrase: email,"
        echo "file storage (S3), AI, face detection, the license and the sign-in keys. Restore them"
        echo "on a new server. This server keeps its own address, ports, folders and database password"
        echo "(and its storage, with --migrate-storage)."
        yes_no "Restore those settings too? (asks for the backup passphrase)" n && with_settings=true
    fi
    if [ "$with_settings" = true ]; then
        WORK_DIR="${WORK_DIR:-$(mktemp -d)}"  # removed by the EXIT trap
        chmod 700 "$WORK_DIR"
        settings_file="$WORK_DIR/settings.env"
        decrypt_settings "$dir" "$id" "$settings_file" || with_settings=false
    fi
    if [ "$with_settings" = true ]; then choose_restore_storage "$backup_storage" "$settings_file"
    else choose_restore_storage "$backup_storage"; fi
    [ "$MIGRATE_STORAGE" = true ] && migrate_env=(-e MIGRATE_STORAGE=1)

    if [ -n "${BACKUP_HOST_PATH:-}" ] && api_running; then
        if [ "$INTERACTIVE" != true ] || yes_no "First back up the library as it is now, so you can go back to it?" y; then safety=true; fi
    fi
    if [ "$INTERACTIVE" = true ]; then
        read -r -p "$(echo -e "${BOLD}Type ${RED}restore${NC}${BOLD} to go ahead, or anything else to stop${NC}: ")" answer
        [ "$answer" = restore ] || die "Nothing changed."
    elif [ "$ASSUME_YES" != true ]; then
        die "Refusing to restore without --yes (non-interactive mode). Nothing changed."
    fi

    if [ "$safety" = true ] && ! ( make_backup ); then
        yes_no "The backup of the current library failed. Restore anyway?" n || die "Nothing changed."
    fi
    if [ "$with_settings" = true ]; then
        apply_restored_settings "$settings_file"
        rm -f "$settings_file"
        prepare_images  # the license in the backup may call for the licensed image
        cp "$ENV_FILE" "$ENV_FILE.bak"; chmod 600 "$ENV_FILE.bak"
        write_env_file "$ENV_FILE"
        write_override
        ok "Settings restored from the backup (the old ones are in .env.bak). This server kept its address, ports, folders and database password$( [ "$MIGRATE_STORAGE" = true ] && echo ", and its storage")."
    fi

    check_host_folders "the same restore again"
    step "Restoring"
    DIE_STATUS=3  # from here, a failure leaves D-cubby stopped
    dc "$ENV_FILE" stop api worker
    dc "$ENV_FILE" up -d postgres
    wait_healthy postgres 120 || die "The database didn't start. See: docker compose logs postgres"
    if ! dc "$ENV_FILE" run --rm --no-deps -T -v "$dir:/restore:ro" -e RESTORE_FROM=/restore -e BACKUP_ID="$id" \
        ${migrate_env[@]+"${migrate_env[@]}"} -e RAILS_LOG_LEVEL=warn api bin/rails d_cubby:backup:restore 2> >(drop_compose_noise); then
        die "The restore stopped (see above). D-cubby is stopped, and its database may be incomplete: fix the problem, then run the same restore again."
    fi
    start_stack
    DIE_STATUS=1
    echo ""
    ok "Restored backup $id. D-cubby is running at ${BOLD}${APP_URL}${NC}"
    if [ "$with_settings" = true ]; then echo "  Test the restored settings with: $(cli_hint check)"; fi
    if [ "$MIGRATE_STORAGE" = true ]; then
        echo "  The library's files are now in $(storage_description)."
        if [ "${STORAGE_PROVIDER:-local}" = s3 ]; then
            echo "  For uploads straight to the bucket, it needs a CORS rule for ${APP_URL}: $(cli_hint check) shows it."
        fi
        echo "  The storage they were in before is unchanged: empty it once you've checked the library."
    fi
}

# The last few characters of a license key, to tell keys apart without showing them.
license_tail() { printf '…%s' "${1: -6}"; }

license_format_ok() {
    printf '%s' "$1" | grep -Eq '^DCUBBY1\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$'
}

# license_field KEY FIELD — a field of the key's payload (customer, expires, max_devices).
# The signature can only be checked by the server, so this is just for recognizing the key.
license_field() {
    local payload json
    payload="$(printf '%s' "$1" | cut -d. -f2 | tr '_-' '/+')"
    case $(( ${#payload} % 4 )) in 2) payload="$payload==" ;; 3) payload="$payload=" ;; esac
    json="$(printf '%s' "$payload" | openssl base64 -d -A 2>/dev/null)" || return 0
    printf '%s' "$json" | sed -n -e "s/.*\"$2\":\"\([^\"]*\)\".*/\1/p" -e "s/.*\"$2\":\([0-9][0-9]*\).*/\1/p" | head -n 1
}

# "Acme Media, expires 2027-12-05, up to 5 Macs", from the key's payload.
license_summary() {
    local customer expires devices
    customer="$(license_field "$1" customer)"
    expires="$(license_field "$1" expires)"
    devices="$(license_field "$1" max_devices)"
    [ -n "$customer" ] || return 0
    printf '%s, expires %s' "$customer" "${expires:-?}"
    if [ "$devices" = 1 ]; then printf ', 1 Mac'; elif [ -n "$devices" ]; then printf ', up to %s Macs' "$devices"; fi
    return 0
}

# True when the key's expiry date has passed (dates are YYYY-MM-DD, so they compare as text).
license_expired() {
    local expires
    expires="$(license_field "$1" expires)"
    [ -n "$expires" ] && [[ "${expires:0:10}" < "$(date +%Y-%m-%d)" ]]
}

edition_label() {
    if is_private; then echo "Licensed Edition (key $(license_tail "${DAM_SYNC_LICENSE:-}"))"; else echo "Community Edition"; fi
}

use_community_edition() {
    OPTIONAL_GEMS=""; DAM_SYNC_LICENSE=""
    ok "Community Edition."
}

# ask_license_key — asks for a key until one looks right; Enter keeps the current key. Fails
# when the person goes back to the Community Edition instead.
ask_license_key() {
    local answer summary
    if [ -n "${DAM_SYNC_LICENSE:-}" ]; then
        summary="$(license_summary "$DAM_SYNC_LICENSE")"
        echo -e "The license key ending in ${BOLD}$(license_tail "$DAM_SYNC_LICENSE")${NC}${summary:+ ($summary)} is set."
        echo "Paste a new key to replace it, or press Enter to keep it."
    fi
    while true; do
        if [ -n "${DAM_SYNC_LICENSE:-}" ]; then
            read -r -s -p "$(echo -e "${BOLD}License key${NC}: ")" answer
        else
            read -r -s -p "$(echo -e "${BOLD}License key${NC} (or press Enter to go back to the Community Edition): ")" answer
        fi
        echo ""
        answer="$(printf '%s' "$answer" | tr -d '[:space:]')"
        if [ -z "$answer" ]; then
            [ -n "${DAM_SYNC_LICENSE:-}" ] && return 0
            return 1
        fi
        if ! license_format_ok "$answer"; then
            warn "That doesn't look like a license key. It starts with DCUBBY1. and has three parts separated by dots."
        elif license_expired "$answer"; then
            warn "That license key expired on $(license_field "$answer" expires). Renew it at https://www.d-cubby.com"
        else
            DAM_SYNC_LICENSE="$answer"
            summary="$(license_summary "$answer")"
            ok "Licensed${summary:+ to $summary}."
            return 0
        fi
        local next=retry
        choose next "What now?" "retry|Enter another key" "community|Go back to the Community Edition"
        [ "$next" = retry ] || return 1
    done
}

# choose_edition — the Community Edition (the public image) or the Licensed Edition (the
# licensed image, which adds desktop sync for the D-cubby Mac app). Sets OPTIONAL_GEMS and
# DAM_SYNC_LICENSE. A first install asks; a reconfigure shows the edition and asks to change it.
choose_edition() {
    if [ "$INTERACTIVE" != true ]; then
        DAM_SYNC_LICENSE="$(printf '%s' "${DAM_SYNC_LICENSE:-}" | tr -d '[:space:]')"
        if is_private && [ -n "$DAM_SYNC_LICENSE" ] && ! license_format_ok "$DAM_SYNC_LICENSE"; then
            die "DAM_SYNC_LICENSE doesn't look like a license key (it starts with DCUBBY1.)"
        fi
        if is_private && ! licensed_version_ok; then die "$LICENSED_VERSION_HELP"; fi
        return
    fi
    step "Edition"
    if [ "$FRESH_INSTALL" != true ]; then
        local summary=""
        is_private && summary="$(license_summary "$DAM_SYNC_LICENSE")"
        echo "This server runs the $(edition_label)${summary:+: $summary}."
        yes_no "Change the edition or the license key?" n || return 0
    fi
    edition_notice
    local edition=community
    is_private && edition=licensed
    choose edition "Which edition are you installing?" \
        "community|Community Edition (free for noncommercial use)" \
        "licensed|Licensed Edition (business use, and sync with the D-cubby Mac app)"
    # Checked before the key and the other questions, so nobody answers them for nothing.
    if [ "$edition" = licensed ] && ! licensed_version_ok; then die "$LICENSED_VERSION_HELP"; fi
    if [ "$edition" = licensed ] && ask_license_key; then
        OPTIONAL_GEMS=sync
        ok "Licensed Edition."
    else
        use_community_edition
    fi
}

# licensed_image_failed — the licensed image couldn't be had (the reason is printed above).
# Interactive: try again, enter another key, or go on with the Community Edition. Returns 0
# to try again, 1 once the Community Edition is chosen.
licensed_image_failed() {
    [ "$INTERACTIVE" = true ] || exit 1
    local next=retry
    if ! licensed_version_ok; then  # trying again or another key can't help
        next=stop
        choose next "What now?" \
            "community|Continue with the Community Edition" \
            "stop|Stop (nothing is saved)"
    else
        choose next "The licensed image couldn't be downloaded. What now?" \
            "retry|Try again" \
            "key|Enter another license key" \
            "community|Continue with the Community Edition" \
            "stop|Stop (nothing is saved)"
    fi
    case "$next" in
        retry) return 0 ;;
        key) ask_license_key && return 0 ;;
        stop) die "Stopped. Nothing was saved." ;;
    esac
    use_community_edition
    return 1
}

generate_secrets() {
    [ -n "${SECRET_KEY_BASE:-}" ] || SECRET_KEY_BASE="$(random_hex 64)"
    [ -n "${JWT_SECRET_KEY:-}" ] || JWT_SECRET_KEY="$(random_hex 32)"
    [ -n "${POSTGRES_PASSWORD:-}" ] || POSTGRES_PASSWORD="$(random_hex 24)"
    # Only needed until the owner account exists; kept so a half-finished setup can resume.
    [ -n "${SETUP_TOKEN:-}" ] || SETUP_TOKEN="$(random_hex 4)-$(random_hex 4)-$(random_hex 4)"
}

# Every setting, to tell whether --specify changed anything.
all_settings() {
    local key
    for key in $KEYS; do printf '%s|' "${!key:-}"; done
}

# --reconfigure --specify: a list of the groups of settings, with what each is set to now.
# Only the chosen group's questions are asked; then another group, or done.
specify_settings() {
    local group storage backups email ai faces watched events
    while true; do
        storage="this server's disk${STORAGE_HOST_PATH:+ ($STORAGE_HOST_PATH)}"
        [ "${STORAGE_PROVIDER:-local}" = s3 ] && storage="S3 bucket ${S3_BUCKET:-}"
        backups="off"
        [ -n "${BACKUP_HOST_PATH:-}" ] && backups="$BACKUP_HOST_PATH${BACKUP_OFFSITE_BUCKET:+, off-site copy}"
        email="${SMTP_HOST:-not set up}"
        events="off"
        [ "${EVENTS_ENABLED:-false}" = true ] && events="on, text messages ${SMS_PROVIDER:-off}"
        ai="off"; [ -n "${DAM_AI_PROVIDER:-}" ] && ai="$DAM_AI_PROVIDER"
        faces="off"; [ "${DAM_FACE_DETECTION_ENABLED:-false}" = true ] && faces="on"
        watched="none"
        [ -n "${WATCHED_MOUNTS:-}" ] && watched="$(printf '%s\n' "$WATCHED_MOUNTS" | tr ',' '\n' | grep -c .) attached"
        step "Settings"
        group=""
        choose group "What do you want to change?" \
            "edition|Edition and license key — $(edition_label)" \
            "address|Address and HTTPS (and Bonjour) — ${APP_URL:-not set}" \
            "uploads|Upload size — ${MAX_UPLOAD_SIZE_GB:-5} GB" \
            "storage|File storage — $storage" \
            "watched|Watched folders — $watched" \
            "backups|Backups and the off-site copy — $backups" \
            "email|Email (SMTP) — $email" \
            "events|Events — $events" \
            "ai|AI tagging — $ai" \
            "faces|Face detection — $faces"
        case "$group" in
            edition) choose_edition ;;
            address) configure_address ;;
            uploads) configure_uploads ;;
            storage) configure_storage ;;
            watched) configure_watched ;;
            backups) configure_backups ;;
            email) configure_smtp ;;
            events) configure_events ;;
            ai) configure_ai ;;
            faces) configure_faces ;;
        esac
        echo ""
        yes_no "Change something else?" n || return 0
    done
}

review() {
    step "Review"
    local key value
    for key in $KEYS; do
        value="${!key:-}"
        [ -z "$value" ] && continue
        if is_secret "$key"; then value="$(mask "$value")"; fi
        [ "$key" = CLOUDFLARE_ORIGIN_CERT ] && value="$(origin_cert_summary)"
        printf "  %-26s %s\n" "$key" "$value"
    done
    local question="Save these settings?"
    [ "$START" = true ] && question="Save these settings and start D-cubby?"
    yes_no "$question" y || die "Nothing saved."
}

wait_healthy() {
    local service="$1" seconds="${2:-300}" id status i=0
    while [ $i -lt "$seconds" ]; do
        id="$(dc "$ENV_FILE" ps -q "$service" 2>/dev/null || true)"
        if [ -n "$id" ]; then
            # Services without a healthcheck (caddy, worker) count as up once running.
            status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}no-check:{{.State.Status}}{{end}}' "$id" 2>/dev/null || true)"
            case "$status" in
                healthy|no-check:running) return 0 ;;
                no-check:exited|no-check:dead|unhealthy) return 1 ;;
            esac
        fi
        sleep 3; i=$((i + 3))
    done
    return 1
}

# ---------------------------------------------------------------------------------------
# LAN HTTPS certificate authority. Caddy keeps it in the caddy_data volume
# (pki/authorities/local). Every computer trusts its root by hand, so the root must never
# change by accident: .env keeps a copy (CADDY_LOCAL_CA, a base64 tar of root.crt and
# root.key) and is the source of truth. Backups save it with the other settings (encrypted),
# --reset carries it over, and start_stack puts it back into the volume when they differ.
# The intermediate isn't kept: Caddy renews it weekly and makes a new one from the root.
# ---------------------------------------------------------------------------------------
CA_DIR=/data/caddy/pki/authorities/local

# caddy_sh SCRIPT — runs SCRIPT with sh in a throwaway caddy container that has the
# caddy_data volume (Compose creates the volume if needed). stdin is passed through.
caddy_sh() {
    dc "$ENV_FILE" run --rm --no-deps -T --entrypoint sh caddy -c "$1" 2> >(drop_compose_noise)
}

# Prints the authority's root and key from the volume as CADDY_LOCAL_CA, or nothing.
read_local_ca() {
    caddy_sh "cd $CA_DIR 2>/dev/null && [ -s root.crt ] && [ -s root.key ] && tar -czf - root.crt root.key | base64 | tr -d '\\n'" || true
}

# Writes CADDY_LOCAL_CA into the volume unless it's already there. Prints "replaced" when
# it changed the volume (Caddy must then restart to use it).
write_local_ca() {
    printf '%s' "$CADDY_LOCAL_CA" | caddy_sh "
        set -e
        t=\$(mktemp -d)
        base64 -d | tar -C \"\$t\" -xzf -
        [ -s \"\$t/root.crt\" ] && [ -s \"\$t/root.key\" ] || exit 3
        if [ -f $CA_DIR/root.crt ] && cmp -s \"\$t/root.crt\" $CA_DIR/root.crt; then exit 0; fi
        mkdir -p $CA_DIR
        rm -f $CA_DIR/intermediate.crt $CA_DIR/intermediate.key
        cp \"\$t/root.crt\" \"\$t/root.key\" $CA_DIR/
        chmod 600 $CA_DIR/root.key
        rm -rf /data/caddy/certificates/local
        echo replaced"
}

# The root certificate (PEM), from .env, else from the volume.
local_ca_root() {
    local ca="${CADDY_LOCAL_CA:-}"
    [ -n "$ca" ] || ca="$(read_local_ca)"
    [ -n "$ca" ] || return 1
    printf '%s' "$ca" | openssl base64 -d -A | tar -xzOf - root.crt
}

ca_fingerprint() { openssl x509 -noout -fingerprint -sha256 | sed 's/^.*=//'; }

# Before the stack starts: put the authority from .env back into the volume (after a reset,
# a restore or a reinstall). Returns 0 when Caddy must restart to pick it up.
sync_local_ca() {
    [ "${CADDY_TLS:-}" = internal ] && [ -n "${CADDY_LOCAL_CA:-}" ] || return 1
    local out
    out="$(write_local_ca)" || { warn "Couldn't put the certificate authority from .env into Caddy's data; Caddy keeps the one it has."; return 1; }
    [ "$out" = replaced ] || return 1
    ok "Put this server's HTTPS certificate authority back (from .env): computers that trust it keep working."
    return 0
}

# After the stack starts: the first time Caddy makes its authority, keep a copy in .env.
save_local_ca() {
    [ "${CADDY_TLS:-}" = internal ] && [ -z "${CADDY_LOCAL_CA:-}" ] || return 0
    local ca="" i=0
    while [ $i -lt 30 ]; do
        ca="$(read_local_ca)"
        [ -n "$ca" ] && break
        sleep 3; i=$((i + 3))
    done
    if [ -z "$ca" ]; then
        warn "Caddy hasn't made its certificate authority yet, so .env has no copy of it. Run $(cli_hint start) again later."
        return 0
    fi
    CADDY_LOCAL_CA="$ca"
    write_env_file "$ENV_FILE"
    ok "Saved a copy of the HTTPS certificate authority in .env (backups include it, encrypted)."
    # The containers read .env when they're created: recreate them so backups see it.
    dc "$ENV_FILE" up -d --remove-orphans 2> >(drop_compose_noise)
}

# Before the stack starts, behind Cloudflare: put the Origin Certificate and key from .env
# into the caddy_data volume when they differ. Returns 0 when Caddy must restart to use them.
# After a switch away from Cloudflare, deletes them from the volume instead.
sync_origin_cert() {
    local out
    if [ "${CADDY_TLS:-}" != cloudflare ]; then
        [ "$REMOVE_ORIGIN" = true ] && caddy_sh "rm -f $ORIGIN_DIR/origin.crt $ORIGIN_DIR/origin.key" >/dev/null
        return 1
    fi
    [ -n "${CLOUDFLARE_ORIGIN_CERT:-}" ] && [ -n "${CLOUDFLARE_ORIGIN_KEY:-}" ] ||
        die "Behind Cloudflare, .env needs the Origin Certificate and its key: run $(cli_hint reconfigure)."
    out="$(printf '%s\n%s\n' "$CLOUDFLARE_ORIGIN_CERT" "$CLOUDFLARE_ORIGIN_KEY" | caddy_sh "
        set -e
        read -r cert; read -r key
        t=\$(mktemp -d)
        printf '%s' \"\$cert\" | base64 -d > \"\$t/origin.crt\"
        printf '%s' \"\$key\" | base64 -d > \"\$t/origin.key\"
        if cmp -s \"\$t/origin.crt\" $ORIGIN_DIR/origin.crt && cmp -s \"\$t/origin.key\" $ORIGIN_DIR/origin.key; then exit 0; fi
        mkdir -p $ORIGIN_DIR
        chmod 700 $ORIGIN_DIR
        cp \"\$t/origin.crt\" \"\$t/origin.key\" $ORIGIN_DIR/
        chmod 600 $ORIGIN_DIR/origin.key
        echo replaced")" || die "Couldn't put the Origin Certificate into Caddy's data."
    [ "$out" = replaced ]
}

# How to trust the authority: printed after installs that use LAN HTTPS.
ca_cert_hint() {
    [ "${CADDY_TLS:-}" = internal ] || return 0
    local fp
    fp="$(local_ca_root 2>/dev/null | ca_fingerprint 2>/dev/null || true)"
    echo ""
    echo "  HTTPS on this network uses D-cubby's own certificate authority. On each computer"
    echo "  that opens D-cubby, trust it once (Keychain Access on a Mac, Trusted Root"
    echo "  Certification Authorities on Windows). Download it on each computer from:"
    echo -e "    ${BOLD}$(trust_url)${NC}"
    echo -e "  or save it here with: ${BOLD}$(cli_hint ca-cert)${NC}"
    [ -n "$fp" ] && echo "  Its SHA-256 fingerprint: $fp"
}

start_stack() {
    check_host_folders
    step "Starting D-cubby"
    prepare_images
    local restart_caddy=false
    sync_local_ca && restart_caddy=true
    sync_origin_cert && restart_caddy=true
    if helper_on; then prepare_helper_dir; fi
    dc "$ENV_FILE" up -d --remove-orphans
    [ "$restart_caddy" = true ] && dc "$ENV_FILE" restart caddy 2> >(drop_compose_noise)
    info "Waiting for the app to be ready (first start creates the database)…"
    local svc
    for svc in api web worker caddy; do
        if wait_healthy "$svc" 300; then ok "$svc is up"; else
            dc "$ENV_FILE" logs --tail 40 "$svc" || true
            die "$svc didn't become healthy. Logs above; see also: docker compose logs $svc"
        fi
    done
    save_local_ca
    apply_bonjour
    apply_helper
    if [ "$RAILS_DISABLE_SSL" = true ]; then
        if curl -fsS -o /dev/null "http://127.0.0.1:${HTTP_PORT}/health" 2>/dev/null; then ok "Reachable through the proxy on port $HTTP_PORT"
        else warn "The proxy on port $HTTP_PORT didn't answer from this machine; check a firewall."; fi
    elif [ "${CADDY_TLS:-}" = tunnel ]; then
        if curl -fsS -o /dev/null "http://127.0.0.1:${HTTP_PORT}/health" 2>/dev/null; then ok "Ready for the tunnel at $(tunnel_service)"
        else warn "D-cubby didn't answer at http://localhost:$HTTP_PORT, so the tunnel can't reach it at $(tunnel_service)."; fi
    fi
}

setup_needed() {
    local body
    body="$(dc "$ENV_FILE" exec -T api curl -fsS http://127.0.0.1:3000/api/v1/setup 2>/dev/null || true)"
    case "$body" in *'"needed":true'*) return 0 ;; esac
    return 1
}

# ---------------------------------------------------------------------------------------
# Existing data: an earlier install's volumes (the project name is fixed, so any folder
# on this server shares them), and wiping them.
# ---------------------------------------------------------------------------------------
DATA_VOLUMES="pgdata storage caddy_data caddy_config"

volume_exists() { docker volume inspect "${PROJECT}_$1" >/dev/null 2>&1; }

# Prints one line per existing volume: name, creation date, size (when measurable quickly).
describe_volumes() {
    local v name created size can_measure=false
    docker image inspect postgres:17 >/dev/null 2>&1 && can_measure=true
    for v in $DATA_VOLUMES; do
        volume_exists "$v" || continue
        name="${PROJECT}_$v"
        created="$(docker volume inspect -f '{{.CreatedAt}}' "$name" 2>/dev/null | cut -c1-16 | tr T ' ')"
        size=""
        if [ "$can_measure" = true ]; then
            size="$(docker run --rm -v "$name:/v:ro" postgres:17 du -sh /v 2>/dev/null | cut -f1 || true)"
        fi
        printf "  %-24s created %s UTC%s\n" "$name" "$created" "${size:+, $size}"
    done
    return 0
}

PG_ID=""
RESET_DB_PASSWORD=false
# Starts (if needed) the existing database container and waits until it accepts connections.
start_existing_postgres() {
    PG_ID="$(docker ps -q --filter "label=com.docker.compose.project=$PROJECT" --filter "label=com.docker.compose.service=postgres" | head -1)"
    if [ -z "$PG_ID" ]; then
        info "Starting the existing database…"
        # Only the password is interpolated into the postgres service; an existing database
        # ignores it, so any value works here.
        printf "POSTGRES_PASSWORD='%s'\nAPP_VERSION='%s'\n" "${POSTGRES_PASSWORD:-probe}" "${APP_VERSION:-latest}" > "$PROBE_FILE"
        chmod 600 "$PROBE_FILE"
        dc "$PROBE_FILE" up -d --wait postgres >/dev/null 2>&1 || return 1
        PG_ID="$(docker ps -q --filter "label=com.docker.compose.project=$PROJECT" --filter "label=com.docker.compose.service=postgres" | head -1)"
        [ -n "$PG_ID" ] || return 1
    fi
    local i=0
    while [ $i -lt 30 ]; do
        docker exec "$PG_ID" pg_isready -q -U d_cubby && return 0
        sleep 1; i=$((i + 1))
    done
    return 1
}

# Tries a password login over the network, the way the app connects. (Connections from
# inside the container's own localhost are trusted without a password, so they prove nothing.)
db_password_works() {
    PGPASSWORD="$1" docker exec -e PGPASSWORD "$PG_ID" \
        psql -h postgres -U d_cubby -d postgres -Atqc 'select 1' >/dev/null 2>&1
}

# Sets the database role's password to POSTGRES_PASSWORD, over the trusted local socket.
reset_db_password() {
    printf "ALTER ROLE d_cubby WITH PASSWORD '%s';\n" "$POSTGRES_PASSWORD" |
        docker exec -i "$PG_ID" psql -U d_cubby -d postgres -v ON_ERROR_STOP=1 -q >/dev/null
}

backup_database() {
    local file
    file="$ROOT/d-cubby-db-$(date +%Y%m%d-%H%M%S).dump"
    start_existing_postgres || die "Couldn't start the database to back it up. Nothing deleted."
    info "Backing up the database to $file…"
    if docker exec "$PG_ID" pg_dump -U d_cubby -Fc d_cubby > "$file" && [ -s "$file" ]; then
        chmod 600 "$file"
        ok "Database backed up: $file"
        echo "  Restore it later with the commands under Backups in DOCUMENTATION/01-INSTALL/README.md."
    else
        rm -f "$file"
        die "The database backup failed. Nothing deleted."
    fi
}

backup_files() {
    local file
    file="d-cubby-files-$(date +%Y%m%d-%H%M%S).tar.gz"
    info "Backing up uploaded files to $ROOT/$file (this can take a while)…"
    if docker run --rm -v "${PROJECT}_storage:/data:ro" -v "$ROOT:/backup" postgres:17 \
        sh -c "tar czf /backup/$file -C /data . && chown $(id -u):$(id -g) /backup/$file"; then
        ok "Files backed up: $ROOT/$file"
    else
        rm -f "$ROOT/$file"
        die "The file backup failed. Nothing deleted."
    fi
}

# wipe_existing [host storage folder] [attached folders] — deletes containers and volumes
# after showing what goes, offering backups, and asking for a typed confirmation.
wipe_existing() {
    local host_storage="${1:-}" mounts="${2:-}" containers answer v
    step "Delete the existing D-cubby data"
    containers="$(docker ps -aq --filter "label=com.docker.compose.project=$PROJECT")"
    local found=false
    for v in $DATA_VOLUMES; do volume_exists "$v" && found=true; done
    if [ "$found" = false ] && [ -z "$containers" ]; then
        ok "No D-cubby data on this server; nothing to delete."
        return 0
    fi
    echo -e "${RED}${BOLD}This permanently deletes:${NC}"
    describe_volumes
    echo "  That is the database (the organization, every user, album, tag and file record),"
    echo "  uploaded files kept in the Docker volume, and the HTTPS certificates."
    echo ""
    echo "Not deleted:"
    if [ -n "$host_storage" ]; then echo "  - files in $host_storage (the folder you chose for files)"
    else echo "  - folders on this server you gave the installer for files"; fi
    if [ -n "$mounts" ]; then echo "$mounts" | tr ',' '\n' | sed -e 's/^[^=]*=/  - attached folder /'
    else echo "  - attached (watched) folders and the originals in them"; fi
    echo "  - S3 buckets (empty the bucket yourself if you used one)"
    echo "  - the backup folder, if backups were set up"
    echo ""
    if [ "$INTERACTIVE" != true ] && [ "$ASSUME_YES" != true ]; then
        die "Refusing to delete data without --yes (non-interactive mode). Nothing deleted."
    fi

    if volume_exists pgdata; then
        if yes_no "Back up the database first?" y; then backup_database; fi
    fi
    if volume_exists storage && [ "$INTERACTIVE" = true ]; then
        if yes_no "Back up the uploaded files in the Docker volume too?" n; then backup_files; fi
    fi

    if [ "$INTERACTIVE" = true ]; then
        read -r -p "$(echo -e "${BOLD}Type ${RED}delete${NC}${BOLD} to delete it all, or anything else to stop${NC}: ")" answer
        [ "$answer" = delete ] || die "Nothing deleted."
    fi

    info "Deleting…"
    # shellcheck disable=SC2086
    [ -n "$containers" ] && docker rm -f $containers >/dev/null
    for v in $DATA_VOLUMES; do
        volume_exists "$v" && docker volume rm "${PROJECT}_$v" >/dev/null
    done
    docker network rm "${PROJECT}_default" >/dev/null 2>&1 || true
    ok "Deleted the existing D-cubby data."
}

# LAN HTTPS: every computer trusts this server's certificate authority by hand, and the
# reset deletes Caddy's data. Offers to keep the authority (default yes); sets KEEP_LOCAL_CA.
keep_ca_through_reset() {
    local tls ca
    tls="$(load_env_file "$ENV_FILE"; printf '%s' "${CADDY_TLS:-}")"
    [ "$tls" = internal ] || return 0
    ca="$(load_env_file "$ENV_FILE"; printf '%s' "${CADDY_LOCAL_CA:-}")"
    if [ -z "$ca" ] && volume_exists caddy_data; then ca="$(read_local_ca)"; fi
    [ -n "$ca" ] || return 0
    echo ""
    echo "This server uses HTTPS from its own certificate authority, which the computers here"
    echo "trust. A new one would have to be trusted again on every computer (the Mac app stops"
    echo "connecting until it is)."
    if yes_no "Keep this server's certificate authority through the reset? (recommended)" y; then
        KEEP_LOCAL_CA="$ca"
        ok "The certificate authority will be kept."
    else
        warn "A new certificate authority will be made. Trust it again on every computer: $(cli_hint ca-cert)"
    fi
}

# Called with --reset: wipe, then set this folder's .env aside so a fresh install follows.
reset_install() {
    local host_storage="" mounts=""
    if [ -f "$ENV_FILE" ]; then
        # Read only what the summary needs, without loading the old settings into this shell.
        host_storage="$(load_env_file "$ENV_FILE"; printf '%s' "${STORAGE_HOST_PATH:-}")"
        mounts="$(load_env_file "$ENV_FILE"; printf '%s' "${WATCHED_MOUNTS:-}")"
        keep_ca_through_reset
    fi
    wipe_existing "$host_storage" "$mounts"
    if [ -f "$ENV_FILE" ]; then
        local aside
        aside="$ENV_FILE.before-reset-$(date +%Y%m%d-%H%M%S)"
        mv "$ENV_FILE" "$aside"
        rm -f "$OVERRIDE_FILE"
        ok "Old settings moved to $aside (delete it once you no longer need them)."
    fi
}

# An earlier install's database exists. Make sure this install's password opens it, or
# let the user choose what to do. Runs before the questions, so nothing is asked twice.
check_existing_data() {
    volume_exists pgdata || return 0
    start_existing_postgres || die "Found an existing D-cubby database, but couldn't start it. See: docker compose logs postgres"
    if [ -n "${POSTGRES_PASSWORD:-}" ] && db_password_works "$POSTGRES_PASSWORD"; then
        return 0
    fi

    echo ""
    if [ -f "$ENV_FILE" ]; then
        warn "This server has an existing D-cubby database, but the password in .env doesn't open it."
    else
        warn "This server already has D-cubby data from an earlier install (perhaps in another folder),"
        warn "but there are no settings (.env) here. Its database only opens with that install's password."
    fi
    describe_volumes

    if [ "$INTERACTIVE" != true ]; then
        die "Can't open the existing database. Either put the earlier install's .env in $ROOT (or pass its
  POSTGRES_PASSWORD), or delete the old data with: ./install.sh --reset --non-interactive --yes"
    fi

    local action="" path
    while true; do
        choose action "What should the installer do?" \
            "adopt|Keep the data: use the earlier install's .env (recommended; keeps every setting)" \
            "password|Keep the data: I don't have that .env, so reset the database password" \
            "wipe|Delete the existing data and start fresh" \
            "quit|Stop and change nothing"
        case "$action" in
            adopt)
                path=""
                ask path "Path to the earlier .env (e.g. /opt/d-cubby/.env)" ""
                path="${path/#\~/$HOME}"
                [ -f "$path" ] || { warn "$path isn't a file."; continue; }
                local candidate
                candidate="$(load_env_file "$path"; printf '%s' "${POSTGRES_PASSWORD:-}")"
                if [ -z "$candidate" ] || ! db_password_works "$candidate"; then
                    warn "The password in $path doesn't open this database either."
                    continue
                fi
                # Keep the version this bundle (or --version) asked for; the old file names the old one.
                local version="$APP_VERSION"
                load_env_file "$path"
                APP_VERSION="$version"
                FRESH_INSTALL=false
                ok "Using the settings from $path. Check them on the next screens; they'll be saved to $ENV_FILE."
                return 0 ;;
            password)
                if [ "$FRESH_INSTALL" = true ]; then
                    echo "Your organization, users and files stay. The earlier install's other settings"
                    echo "(address, storage, email…) are asked again, and everyone has to sign in again."
                else
                    echo "Your data and the settings in .env stay; the database is set to .env's password."
                fi
                yes_no "Reset the database password?" y || continue
                generate_secrets
                # Done after the settings are saved, so stopping at the review changes nothing.
                RESET_DB_PASSWORD=true
                ok "The database password will be reset when you save the settings."
                return 0 ;;
            wipe)
                wipe_existing "${STORAGE_HOST_PATH:-}" "${WATCHED_MOUNTS:-}"
                return 0 ;;
            quit)
                echo "Nothing changed. To upgrade an existing install, run the new installer from that"
                echo "install's folder, or copy its .env here first."
                exit 0 ;;
        esac
    done
}

# ---------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------
# The word art greets a first install; other runs get the plain title.
if [ -n "${DCUBBY_DOCKER_GROUP:-}" ]; then
    unset DCUBBY_DOCKER_GROUP  # started again by rerun_in_docker_group: already greeted
elif [ "$MODE" = install ] && [ ! -f "$ENV_FILE" ]; then
    banner
    beta_notice
    if [ "$INTERACTIVE" = true ]; then
        yes_no "Continue installing the D-cubby beta?" y || { info "Nothing was installed."; exit 0; }
    fi
elif [ "$JSON" = true ]; then
    banner plain >&2  # stdout carries only the JSON
elif [ "$MODE" = check-folders ]; then
    :  # asked before every dcubby start: says something only when a folder is missing
else
    banner plain
    [ "$MODE" = upgrade ] && beta_notice short
fi

# --check-folders: are the folders D-cubby uses there? dcubby start and restart ask first.
if [ "$MODE" = check-folders ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). Install it first: $(cli_hint install)"
    load_env_file "$ENV_FILE"
    check_host_folders
    exit 0
fi

# --ca-cert FILE: the LAN HTTPS root certificate, for computers to trust.
if [ "$MODE" = ca-cert ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). Install it first: $(cli_hint install)"
    load_env_file "$ENV_FILE"
    APP_VERSION="${APP_VERSION:-latest}"
    [ "${CADDY_TLS:-}" = internal ] || die "This server doesn't use LAN HTTPS, so there's no certificate to trust. (Choose it with $(cli_hint reconfigure).)"
    pem="$(local_ca_root)" || die "Caddy hasn't made its certificate authority yet. Start D-cubby ($(cli_hint start)), then try again."
    printf '%s\n' "$pem" > "$CA_FILE_OPT" || die "Couldn't write $CA_FILE_OPT"
    ok "Saved D-cubby's root certificate to $CA_FILE_OPT"
    echo "  SHA-256 fingerprint: $(printf '%s\n' "$pem" | ca_fingerprint)"
    echo ""
    echo "  Copy it to each computer that opens D-cubby (or download it there from"
    echo "  $(trust_url)), then trust it once:"
    echo "  - Mac: double-click it, choose the System keychain, then in Keychain Access open it,"
    echo "    expand Trust and set \"When using this certificate\" to Always Trust."
    echo "  - Windows: double-click it, Install Certificate, Local Machine, then place it in"
    echo "    Trusted Root Certification Authorities."
    echo "  - iPhone and iPad: AirDrop or email it, install the profile in Settings, then turn"
    echo "    it on in Settings > General > About > Certificate Trust Settings."
    echo "  Compare the fingerprint shown there with the one above."
    exit 0
fi

if [ "$MODE" = check ]; then
    [ -f "$ENV_FILE" ] || die "No .env here. Run ./install.sh first."
    load_env_file "$ENV_FILE"
    [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
    APP_VERSION="${APP_VERSION:-latest}"
    write_env_file "$PENDING_FILE"
    images_ready=true
    [ "$BUILD" = true ] && { images_ready=false; prepare_images; }
    step "Live checks"
    status=0
    run_check storage || status=1
    if [ -n "${SMTP_HOST:-}" ]; then
        if [ -n "$TEST_EMAIL" ]; then run_check smtp -e "TO=$TEST_EMAIL" || status=1
        else echo "SKIP smtp: pass --test-email you@example.org to send a test email"; fi
    fi
    if [ -n "${SMS_PROVIDER:-}" ]; then
        run_check sms -e "TO=$TEST_MOBILE" || status=1
        [ -n "$TEST_MOBILE" ] || echo "     (pass --test-mobile +15551234567 to send a test text)"
    fi
    [ -n "${DAM_AI_PROVIDER:-}" ] && { run_check ai || status=1; }
    [ "${DAM_FACE_DETECTION_ENABLED:-false}" = true ] && { run_check faces || status=1; }
    [ -n "${BACKUP_HOST_PATH:-}" ] && { run_check backups || status=1; }
    [ -n "${BACKUP_OFFSITE_BUCKET:-}" ] && { run_check offsite || status=1; }
    if [ "${CADDY_TLS:-}" = internal ]; then
        if fp="$(local_ca_root 2>/dev/null | ca_fingerprint 2>/dev/null)" && [ -n "$fp" ]; then
            echo "OK   https: LAN HTTPS certificate authority, SHA-256 $fp"
            if [ -z "${CADDY_LOCAL_CA:-}" ]; then
                echo "     (no copy in .env yet: start D-cubby with $(cli_hint start) to save one)"
            fi
            echo "     Computers must trust it: $(trust_url) or $(cli_hint ca-cert)"
        else
            echo "FAIL https: Caddy has no certificate authority yet (is D-cubby running?)"; status=1
        fi
    fi
    [ "${CADDY_TLS:-}" = cloudflare ] && { run_check cloudflare || status=1; }
    if [ "${CADDY_TLS:-}" = tunnel ]; then
        run_check tunnel || status=1
        tunnel_port_check || status=1
    fi
    if [ "${BONJOUR:-}" = on ]; then
        name="${BONJOUR_NAME:-dcubby.local}"
        is_macos && name="$(mac_local_name)"
        if bonjour_running; then
            echo "OK   bonjour: announcing D-cubby on this network as $name"
            if local_name_taken "$name"; then
                echo "FAIL bonjour: another device also answers for $name"; status=1
            fi
        else
            echo "FAIL bonjour: the announcement isn't running (start D-cubby with $(cli_hint start))"; status=1
        fi
    fi
    if helper_on; then
        if helper_running; then echo "OK   helper: the server helper is running (the D-cubby Mac app can manage this server)"
        elif [ "$SERVER_HELPER" = manual ]; then echo "FAIL helper: the server helper isn't running (start it: dcubby helper run)"; status=1
        else echo "FAIL helper: the server helper isn't running (start it again: dcubby helper on)"; status=1; fi
    fi
    if [ $status -eq 0 ]; then ok "All configured integrations work."; else die "Some checks failed (see above)."; fi
    exit 0
fi

# --watchers changes only the folders attached for watched folders, then restarts D-cubby
# so that its containers see them.
if [ "$MODE" = watchers ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). Install it first: $(cli_hint install)"
    [ "$INTERACTIVE" = true ] || die "Attaching folders asks questions: run it in a terminal."
    preflight
    load_env_file "$ENV_FILE"
    [ -n "$SHELL_OPTIONAL_GEMS" ] && OPTIONAL_GEMS="$SHELL_OPTIONAL_GEMS"
    [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
    APP_VERSION="${APP_VERSION:-latest}"
    mounts_before="${WATCHED_MOUNTS:-}"
    configure_watched
    if [ "$WATCHED_MOUNTS" = "$mounts_before" ]; then
        ok "Nothing changed: the same folders are attached."
        exit 0
    fi
    cp "$ENV_FILE" "$ENV_FILE.bak"; chmod 600 "$ENV_FILE.bak"
    write_env_file "$ENV_FILE"
    write_override
    ok "Settings saved to .env."
    [ "$START" = true ] || { info "Restart D-cubby to attach them: docker compose up -d"; exit 0; }
    start_stack
    echo ""
    if [ -n "$WATCHED_MOUNTS" ]; then
        ok "D-cubby can see these folders:"
        printf '%s\n' "$WATCHED_MOUNTS" | tr ',' '\n' | sed -e 's|^\([^=]*\)=\(.*\)$|  /watched/\1  →  \2|'
        echo ""
        echo -e "  Next, open ${BOLD}${APP_URL}/settings/watched-folders${NC} and add a watched folder"
        echo "  for one of them (or a subfolder), with how often to scan it."
    else
        ok "No folders are attached now."
    fi
    exit 0
fi

# Backups: --backups sets them up (then restarts D-cubby so its containers see the folder),
# --backup-offsite sets up only the off-site copy, --backup makes one now, --list-backups
# lists them and --restore puts one back.
if [ "$MODE" = backups ] || [ "$MODE" = backup-offsite ] || [ "$MODE" = backup ] || [ "$MODE" = list-backups ] || [ "$MODE" = restore ] \
    || [ "$MODE" = show-backup ] || [ "$MODE" = status ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). On a new server, install it first ($(cli_hint install)), then restore."
    load_env_file "$ENV_FILE"
    [ -n "$SHELL_OPTIONAL_GEMS" ] && OPTIONAL_GEMS="$SHELL_OPTIONAL_GEMS"
    [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
    APP_VERSION="${APP_VERSION:-latest}"
    case "$MODE" in
        backup) make_backup ;;
        list-backups) list_backups ;;
        show-backup) show_backup ;;
        status) status_json ;;
        restore) preflight; restore_backup ;;
        backups|backup-offsite)
            preflight
            before="$(backup_settings)"
            if [ "$MODE" = backups ]; then
                take_env_settings BACKUP_HOST_PATH BACKUP_PASSPHRASE
                configure_backups
            else
                [ -n "${BACKUP_HOST_PATH:-}" ] || die "Each backup is made in a folder on this server, then copied off-site. Set up backups first: $(cli_hint backups)"
                if [ "$OFFSITE_OFF" = true ]; then
                    clear_offsite
                else
                    take_env_settings BACKUP_OFFSITE_ENDPOINT BACKUP_OFFSITE_REGION BACKUP_OFFSITE_BUCKET BACKUP_OFFSITE_PREFIX \
                        BACKUP_OFFSITE_ACCESS_KEY_ID BACKUP_OFFSITE_SECRET_ACCESS_KEY BACKUP_OFFSITE_FORCE_PATH_STYLE
                    configure_offsite
                fi
            fi
            if [ "$(backup_settings)" = "$before" ]; then
                ok "Nothing changed."
                exit 0
            fi
            cp "$ENV_FILE" "$ENV_FILE.bak"; chmod 600 "$ENV_FILE.bak"
            write_env_file "$ENV_FILE"
            write_override
            ok "Settings saved to .env."
            [ "$START" = true ] || { info "Restart D-cubby to use them: docker compose up -d"; exit 0; }
            start_stack
            echo ""
            if [ -n "$BACKUP_HOST_PATH" ]; then
                ok "Backups go to $BACKUP_HOST_PATH${BACKUP_OFFSITE_BUCKET:+, and are copied to $(offsite_location)}."
                if yes_no "Make the first backup now?" y; then make_backup; else echo "Make one any time with: $(cli_hint backup)"; fi
            else
                ok "Backups are off. Backups already made stay in their folder."
            fi
            ;;
    esac
    exit 0
fi

# --storage changes where new files are stored. Files already in the library stay where they
# are: a restore with --migrate-storage moves them (from a backup made before the change).
if [ "$MODE" = storage ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). Install it first: $(cli_hint install)"
    load_env_file "$ENV_FILE"
    [ -n "$SHELL_OPTIONAL_GEMS" ] && OPTIONAL_GEMS="$SHELL_OPTIONAL_GEMS"
    [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
    APP_VERSION="${APP_VERSION:-latest}"
    preflight
    storage_settings() { local key; for key in $STORAGE_KEYS STORAGE_HOST_PATH; do printf '%s|' "${!key:-}"; done; }
    before="$(storage_settings)"
    was="$(storage_description)"
    # shellcheck disable=SC2086  # STORAGE_KEYS is a list of names
    take_env_settings $STORAGE_KEYS STORAGE_HOST_PATH
    configure_storage
    if [ "$(storage_settings)" = "$before" ]; then
        ok "Nothing changed."
        exit 0
    fi
    echo ""
    echo -e "${BOLD}New files will go to $(storage_description).${NC} Files already in the library stay in"
    echo "$was, and D-cubby may not open them until they're moved. Move them right after this"
    echo "change: restore a backup made before it with $(cli_hint restore) --migrate-storage."
    if [ "$INTERACTIVE" = true ]; then
        yes_no "Change where files are stored?" n || die "Nothing changed."
    elif [ "$ASSUME_YES" != true ]; then
        die "Refusing to change the storage without --yes (non-interactive mode). Nothing changed."
    fi
    cp "$ENV_FILE" "$ENV_FILE.bak"; chmod 600 "$ENV_FILE.bak"
    write_env_file "$ENV_FILE"
    write_override
    ok "Settings saved to .env (the old ones are in .env.bak)."
    [ "$START" = true ] || { info "Restart D-cubby to use them: docker compose up -d"; exit 0; }
    start_stack
    echo ""
    ok "New files go to $(storage_description)."
    echo "  Move the library's files there: $(cli_hint restore) --migrate-storage"
    exit 0
fi

# --helper on|off turns the server helper on or off (see "Server helper" above).
if [ "$MODE" = helper ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). Install it first: $(cli_hint install)"
    load_env_file "$ENV_FILE"
    [ -n "$SHELL_OPTIONAL_GEMS" ] && OPTIONAL_GEMS="$SHELL_OPTIONAL_GEMS"
    [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
    APP_VERSION="${APP_VERSION:-latest}"
    case "$HELPER_OPT" in
        on)
            is_private || die "The server helper comes with the Licensed Edition (it lets the D-cubby Mac app manage this server). Add a license first: dcubby license add KEY"
            if [ "$NO_AGENT" = true ]; then
                new_helper=manual
            else
                [ -n "${DCUBBY_SELF:-}" ] || die "Turn the server helper on with dcubby: dcubby helper on"
                if ! is_macos; then
                    command -v systemctl >/dev/null 2>&1 ||
                        die "No systemd here to keep the helper running. Use --no-agent and keep dcubby helper run running yourself."
                    case "$(id -u)" in 0|1000) ;; *)
                        die "On Linux the helper runs as root or as uid 1000 (the app's account), to share its folder with D-cubby. Run it with sudo, or use --no-agent and run dcubby helper run as one of those." ;;
                    esac
                fi
                new_helper=on
            fi
            ;;
        off) new_helper=off ;;
        *) die "--helper is on or off" ;;
    esac
    if [ "${SERVER_HELPER:-off}" = "$new_helper" ]; then
        apply_helper
        ok "Nothing changed: the server helper is already $new_helper."
        exit 0
    fi
    preflight
    SERVER_HELPER="$new_helper"
    helper_on && prepare_helper_dir
    cp "$ENV_FILE" "$ENV_FILE.bak"; chmod 600 "$ENV_FILE.bak"
    write_env_file "$ENV_FILE"
    write_override
    ok "Settings saved to .env."
    if [ "$START" = true ]; then start_stack; else apply_helper; info "Restart D-cubby to use them: docker compose up -d"; fi
    echo ""
    case "$SERVER_HELPER" in
        on) ok "The server helper is on: sign in to the D-cubby Mac app as the owner to manage this server's backups." ;;
        manual) ok "The server helper is on. Keep it running yourself: dcubby helper run" ;;
        off) ok "The server helper is off: the Mac app can no longer manage this server." ;;
    esac
    exit 0
fi

# --upgrade, --license KEY and --remove-license change one thing in an existing install.
if [ "$MODE" = upgrade ] || [ "$MODE" = license ] || [ "$MODE" = remove-license ]; then
    [ -f "$ENV_FILE" ] || die "D-cubby isn't installed here (no .env). Install it first: ./install.sh"
    preflight
    load_env_file "$ENV_FILE"
    [ -n "$SHELL_OPTIONAL_GEMS" ] && OPTIONAL_GEMS="$SHELL_OPTIONAL_GEMS"
    case "$MODE" in
        upgrade)
            [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
            # A release bundle's VERSION is the version it upgrades to.
            if [ -z "$VERSION_OPT" ] && [ -f "$ROOT/VERSION" ]; then APP_VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"; fi
            APP_VERSION="${APP_VERSION:-latest}"
            step "Upgrading D-cubby to ${APP_VERSION}"
            ;;
        license)
            [ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
            step "Switching to the Licensed Edition"
            ;;
        remove-license)
            step "Going back to the Community Edition"
            if ! is_private; then ok "This install already runs the Community Edition."; exit 0; fi
            echo "Desktop sync stops: Macs can't sync, but they keep their downloaded files. Their"
            echo "devices stay listed, so adding a license again brings them back."
            [ "$ASSUME_YES" = true ] || yes_no "Remove the license and go back to the Community Edition?" n || die "Nothing changed."
            DAM_SYNC_LICENSE=""; OPTIONAL_GEMS=""
            ;;
    esac
    if [ -n "$LICENSE_OPT" ]; then
        LICENSE_OPT="$(printf '%s' "$LICENSE_OPT" | tr -d '[:space:]')"
        license_format_ok "$LICENSE_OPT" || die "That doesn't look like a license key (it starts with DCUBBY1.)."
        DAM_SYNC_LICENSE="$LICENSE_OPT"; OPTIONAL_GEMS=sync
        summary="$(license_summary "$DAM_SYNC_LICENSE")"
        ok "License key ending in $(license_tail "$DAM_SYNC_LICENSE")${summary:+ ($summary)}."
    fi
    APP_VERSION="${APP_VERSION:-latest}"
    # A folder that isn't there would stop D-cubby from starting after the change: say so
    # before changing anything.
    [ "$START" = true ] && check_host_folders "the same command again"
    # Nothing is saved until the images are ready, so a refused key or failed download
    # leaves this install as it was.
    prepare_images
    cp "$ENV_FILE" "$ENV_FILE.bak"; chmod 600 "$ENV_FILE.bak"
    write_env_file "$ENV_FILE"
    write_override
    ok "Settings saved to .env."
    [ "$START" = true ] || { info "Start D-cubby with: docker compose up -d"; exit 0; }
    start_stack
    echo ""
    ok "D-cubby ${APP_VERSION} is running at ${BOLD}${APP_URL}${NC}"
    if is_private; then
        ok "Licensed Edition: desktop sync is on. Sign in from the D-cubby Mac app with your D-cubby account."
    else
        info "This is the Community Edition. For business use and syncing with the D-cubby Mac app, get a license at https://www.d-cubby.com"
    fi
    exit 0
fi

preflight
[ "$RESET" = true ] && reset_install
if [ -n "$KEEP_LOCAL_CA" ]; then CADDY_TLS="${CADDY_TLS:-internal}"; CADDY_LOCAL_CA="$KEEP_LOCAL_CA"; fi

FRESH_INSTALL=true
[ -f "$ENV_FILE" ] && FRESH_INSTALL=false
if [ -f "$ENV_FILE" ]; then
    if [ "$MODE" = install ] && [ "$INTERACTIVE" = true ]; then
        warn "D-cubby is already configured here (.env exists)."
        yes_no "Change its settings (same as --reconfigure)?" y || exit 0
        MODE=reconfigure
    fi
    # In --non-interactive mode, variables set in the environment replace .env values.
    if [ "$INTERACTIVE" != true ]; then
        for key in $KEYS; do
            [ -n "${!key+x}" ] && printf -v "__override_$key" '%s' "${!key}"
        done
    fi
    load_env_file "$ENV_FILE"
    if [ "$INTERACTIVE" != true ]; then
        for key in $KEYS; do
            override="__override_$key"
            [ -n "${!override+x}" ] && printf -v "$key" '%s' "${!override}"
        done
    fi
    cp "$ENV_FILE" "$ENV_FILE.bak"
    chmod 600 "$ENV_FILE.bak"
fi
[ -n "$SHELL_OPTIONAL_GEMS" ] && OPTIONAL_GEMS="$SHELL_OPTIONAL_GEMS"
if [ -n "$LICENSE_OPT" ]; then
    LICENSE_OPT="$(printf '%s' "$LICENSE_OPT" | tr -d '[:space:]')"
    license_format_ok "$LICENSE_OPT" || die "That doesn't look like a license key (it starts with DCUBBY1.)."
    DAM_SYNC_LICENSE="$LICENSE_OPT"; OPTIONAL_GEMS=sync
fi
normalize_bonjour

# Non-interactive: environment variables win over .env values. They're already exported
# into this shell, so only fill in defaults here.
[ -n "$VERSION_OPT" ] && APP_VERSION="$VERSION_OPT"
# A release bundle ships a VERSION file, so it installs the images it was made for.
if [ -z "${APP_VERSION:-}" ] && [ -f "$ROOT/VERSION" ]; then APP_VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"; fi
APP_VERSION="${APP_VERSION:-latest}"
STORAGE_PROVIDER="${STORAGE_PROVIDER:-local}"
S3_REGION="${S3_REGION:-us-east-1}"
SMTP_PORT="${SMTP_PORT:-587}"
AWS_REGION="${AWS_REGION:-us-east-1}"
DAM_FACE_DETECTION_ENABLED="${DAM_FACE_DETECTION_ENABLED:-false}"
WATCHED_FOLDER_KEEP_ORIGINALS="${WATCHED_FOLDER_KEEP_ORIGINALS:-true}"
WEB_CONCURRENCY="${WEB_CONCURRENCY:-2}"
RAILS_MAX_THREADS="${RAILS_MAX_THREADS:-5}"
JOB_CONCURRENCY="${JOB_CONCURRENCY:-1}"
if [ "$INTERACTIVE" != true ] && [ -z "${APP_DOMAIN:-}${APP_HOST:-}${APP_URL:-}" ]; then
    die "--non-interactive needs APP_DOMAIN (HTTPS) or APP_HOST (plain HTTP)"
fi

check_existing_data
generate_secrets
if [ "$SPECIFY" = true ]; then
    settings_before="$(all_settings)"
    specify_settings
    if [ "$(all_settings)" = "$settings_before" ]; then
        ok "Nothing changed: D-cubby keeps running as it is."
        exit 0
    fi
else
    choose_edition
    configure_address
    configure_uploads
    configure_storage
    configure_watched
    configure_backups
    configure_smtp
    configure_events
    configure_ai
    configure_faces
fi
[ "$INTERACTIVE" = true ] && review

write_env_file "$ENV_FILE"
write_override
ok "Settings saved to .env (private: only this user can read it)."

if [ "$RESET_DB_PASSWORD" = true ]; then
    start_existing_postgres || die "Couldn't start the existing database to reset its password."
    reset_db_password || die "Couldn't reset the database password."
    db_password_works "$POSTGRES_PASSWORD" || die "The database still rejects the new password."
    ok "The existing database now uses the password in .env."
fi

if [ "$START" != true ]; then
    info "Start D-cubby with: docker compose up -d"
    exit 0
fi

start_stack

echo ""
ok "D-cubby is running at ${BOLD}${APP_URL}${NC}"
ca_cert_hint
cloudflare_steps
tunnel_steps
tunnel_site_check
if [ "$RAILS_DISABLE_SSL" = true ]; then
    echo "  Open it by typing the whole address, http:// included, then bookmark it."
fi
if setup_needed; then
    echo ""
    echo -e "  Finish setup in your browser: ${BOLD}${APP_URL}/setup${NC}"
    echo -e "  Setup token:                  ${BOLD}${SETUP_TOKEN}${NC}"
    echo ""
    echo "  Keep the token private; it works only until the first account is created."
fi
echo ""
if [ -n "${DCUBBY_CLI:-}" ]; then  # run by the dcubby command
    echo "  Change settings:  dcubby reconfigure"
    echo "  Watched folders:  dcubby watchers"
    echo "  Test services:    dcubby check"
    if [ -n "${BACKUP_HOST_PATH:-}" ]; then echo "  Back up now:      dcubby backup"
    else echo "  Set up backups:   dcubby backup setup"; fi
    echo "  Upgrade:          dcubby upgrade"
    echo "  Status and logs:  dcubby status · dcubby logs"
else
    echo "  Change settings:  ./install.sh --reconfigure"
    echo "  Watched folders:  ./install.sh --watchers"
    echo "  Test services:    ./install.sh --check"
    if [ -n "${BACKUP_HOST_PATH:-}" ]; then echo "  Back up now:      ./install.sh --backup"
    else echo "  Set up backups:   ./install.sh --backups"; fi
    echo "  Logs:             docker compose logs -f"
fi
