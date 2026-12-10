#!/usr/bin/env bash
# Installs the store, or brings an installed one in line with .env. Safe to run again: each step checks what is
# already done.
#
#   cp .env.example .env   # and fill it in
#   bin/setup.sh
#
# What it does, in order: checks the prerequisites; starts the database and PrestaShop, which installs itself with its
# sample data the first time; sets the addresses, HTTPS, friendly URLs, the languages and, with CLASSIC_DOMAIN, a
# second shop with the Classic theme; installs the IRIOS Media module from its repository and the cookie consent module
# of this repository; starts Caddy. At the end of the first installation, it prints the back office password, once.
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "$0")/lib.sh"

# --- Prerequisites ----------------------------------------------------------------------------------------------------

say "Checking prerequisites"
command -v docker >/dev/null || die "Docker is not installed (see README.md, Requirements)."
docker compose version >/dev/null 2>&1 || die "The Docker Compose plugin is not installed (see README.md, Requirements)."
command -v git >/dev/null || die "git is not installed."
for tool in unzip zip rsync; do
    command -v "$tool" >/dev/null || die "$tool is not installed (sudo apt install $tool)."
done
load_env

[[ -n ${SHOP_DOMAIN:-} ]] || die "Set SHOP_DOMAIN in .env."
[[ ${CLASSIC_DOMAIN:-} != "$SHOP_DOMAIN" ]] || die "CLASSIC_DOMAIN must be different from SHOP_DOMAIN."
[[ ${TLS_MODE:-letsencrypt} =~ ^(letsencrypt|cloudflare-flexible|internal|http)$ ]] \
    || die "TLS_MODE must be letsencrypt, cloudflare-flexible, internal or http."
if [[ ${TLS_MODE:-letsencrypt} == letsencrypt ]]; then
    [[ -n ${ACME_EMAIL:-} && ${ACME_EMAIL} != *example.com ]] || die "Set ACME_EMAIL in .env to a real address (Let's Encrypt needs it)."
fi
if [[ -n ${BASIC_AUTH_USER:-} && ${BASIC_AUTH_HASH:-} != \$2* ]]; then
    die "BASIC_AUTH_USER is set but BASIC_AUTH_HASH is not a hash. Make one with: docker compose run --rm --no-deps caddy caddy hash-password"
fi
for var in DB_PASSWORD DB_ROOT_PASSWORD; do
    [[ ${!var:-} =~ ^change-me ]] && die "Set $var in .env (for example with: openssl rand -hex 24)."
done
[[ ${ADMIN_PATH:-} =~ ^[A-Za-z0-9_]+$ && ${ADMIN_PATH} != admin_change_me ]] \
    || die "Set ADMIN_PATH in .env: letters, digits and _, hard to guess (for example admin_7f3k9)."
[[ ${ADMIN_EMAIL:-} == *@* ]] || die "Set ADMIN_EMAIL in .env."
[[ ${LANGUAGES:-en} =~ ^[a-z]{2}(,[a-z]{2})*$ ]] || die "LANGUAGES must be ISO codes separated by commas, for example en,es."

if [[ $(uname -s) == Linux ]]; then
    total_kb=$(awk '/^(MemTotal|SwapTotal):/ {s += $2} END {print s}' /proc/meminfo)
    (( total_kb >= 1900000 )) || warn "Memory plus swap is under 2 GB: add swap (docs/aws.md)."
fi

# --- PrestaShop --------------------------------------------------------------------------------------------------------

NEW_PASSWORD=""
if docker compose ps --status running --services 2>/dev/null | grep -qx prestashop && is_installed; then
    echo "PrestaShop is already installed."
else
    # The password of the first installation only: PrestaShop keeps it; changing .env later does not change it
    if ! docker volume inspect "$(basename "$ROOT")_prestashop" >/dev/null 2>&1; then
        NEW_PASSWORD="$(openssl rand -base64 48 | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-20)7a"
        # Kept right away (only you can read it), so a later step that fails cannot lose it
        (umask 077 && printf 'PrestaShop back office\n  email: %s\n  password: %s\n' "$ADMIN_EMAIL" "$NEW_PASSWORD" > admin-password.txt)
    fi
    say "Starting the database and PrestaShop (the first start installs PrestaShop: a few minutes)"
    ADMIN_PASSWORD_INITIAL="$NEW_PASSWORD" docker compose up -d --wait db
    ADMIN_PASSWORD_INITIAL="$NEW_PASSWORD" docker compose up -d prestashop
    # Installed when PrestaShop's configuration exists, the installer folder is gone and Apache answers
    for _ in $(seq 1 120); do
        if is_installed && ! in_ps_root test -d /var/www/html/install-done 2>/dev/null \
            && [[ $(in_ps_root curl -s -o /dev/null -w '%{http_code}' http://localhost/ 2>/dev/null || true) =~ ^[23] ]]; then
            break
        fi
        sleep 10
    done
    is_installed || die "PrestaShop did not finish installing: see docker compose logs prestashop"
    echo "Installed."
fi

# --- Settings ------------------------------------------------------------------------------------------------------------

say "Store settings (TLS_MODE=${TLS_MODE:-letsencrypt})"
ps_script configure.php "$PS_DOMAIN_WITH_PORT" "$( [[ -n ${CLASSIC_DOMAIN:-} ]] && host_with_port "$CLASSIC_DOMAIN" )" \
    "$PS_ENABLE_SSL" "${LANGUAGES:-en}"

# --- IRIOS Media module ----------------------------------------------------------------------------------------------------

fetch_irios_module
if console prestashop:module list 2>/dev/null | grep -q 'iriosmedia.*installed'; then
    console prestashop:module upgrade iriosmedia >/dev/null 2>&1 || true
    echo "IRIOS Media module already installed: updated to what was copied."
else
    console prestashop:module install iriosmedia
fi
# PrestaShop's console installs it for the default shop only: enabled in every shop
ps_script enable-module.php iriosmedia

# --- Cookie consent ------------------------------------------------------------------------------------------------------

# A cookie banner that sends the shopper's choice as Google Consent Mode v2, as a real store has
install_consent_module
clear_cache

# --- Web server ----------------------------------------------------------------------------------------------------------

say "Starting Caddy"
docker compose up -d caddy

# --- Done ------------------------------------------------------------------------------------------------------------------

say "Ready"
echo "Hummingbird shop: $(store_url "$SHOP_DOMAIN")"
[[ -n ${CLASSIC_DOMAIN:-} ]] && echo "Classic shop:     $(store_url "$CLASSIC_DOMAIN")"
echo "Back office:      $(store_url "$SHOP_DOMAIN")${ADMIN_PATH}/  (email: $ADMIN_EMAIL)"
if [[ -n $NEW_PASSWORD ]]; then
    echo
    echo "Back office password: $NEW_PASSWORD"
    echo "Keep it in your password manager now, then delete admin-password.txt (it holds a copy, readable only by you)."
fi
[[ -n ${BASIC_AUTH_USER:-} ]] && echo "The browser asks first for the password protection user ($BASIC_AUTH_USER)."
echo
echo "Next: connect the store to IRIOS Media (docs/irios-media.md)."
