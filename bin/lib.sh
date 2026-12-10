# Shared by the bin/ scripts (sourced, not run). Reads .env and gives small helpers to run commands in the containers.
# shellcheck shell=bash

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

say() { printf '\n==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# Reads .env without running it as a script: KEY=value lines, an optional " # comment" after the value, and values in
# single or double quotes kept as they are written.
load_env() {
    [[ -f .env ]] || die "Missing .env: copy .env.example to .env and fill it in (see README.md)."
    local line key value
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
        key="${BASH_REMATCH[1]}"
        value="${BASH_REMATCH[2]}"
        if [[ $value =~ ^\'([^\']*)\' ]]; then
            value="${BASH_REMATCH[1]}"
        elif [[ $value =~ ^\"([^\"]*)\" ]]; then
            value="${BASH_REMATCH[1]}"
        else
            value="${value%%[[:space:]]#*}"
            value="${value%"${value##*[![:space:]]}"}"
        fi
        export "$key=$value"
    done < .env
    derive_settings
}

# Values docker-compose.yml needs that follow from .env
derive_settings() {
    export PS_ENABLE_SSL=1
    uses_https || export PS_ENABLE_SSL=0
    # PrestaShop's domain carries the port when it is not the standard one (your computer)
    export PS_DOMAIN_WITH_PORT="$(host_with_port "$SHOP_DOMAIN")"
}

# A shop domain as shoppers type it: with the port when TLS_MODE uses one that is not standard
host_with_port() {
    case "${TLS_MODE:-letsencrypt}" in
        http) [[ ${HTTP_PORT:-80} == 80 ]] && printf '%s' "$1" || printf '%s:%s' "$1" "$HTTP_PORT" ;;
        cloudflare-flexible) printf '%s' "$1" ;;
        *) [[ ${HTTPS_PORT:-443} == 443 ]] && printf '%s' "$1" || printf '%s:%s' "$1" "$HTTPS_PORT" ;;
    esac
}

uses_https() { [[ ${TLS_MODE:-letsencrypt} != http ]]; }

store_url() {
    if uses_https; then printf 'https://%s/' "$(host_with_port "$1")"; else printf 'http://%s/' "$(host_with_port "$1")"; fi
}

# A command in the prestashop container, as www-data (the owner of the store files). Run as root, PrestaShop's console
# leaves its cache unwritable for the web server.
in_ps() { docker compose exec -T -u www-data prestashop "$@"; }
in_ps_root() { docker compose exec -T prestashop "$@"; }
console() { in_ps php bin/console "$@"; }

# A PHP script of docker/prestashop, run inside PrestaShop (it loads config/config.inc.php), with arguments
ps_script() {
    local script="$1"
    shift
    in_ps php -d memory_limit=-1 -- "$@" < "docker/prestashop/$script"
}

# A SQL query in the database, with the credentials the db container already has.
sql() {
    docker compose exec -T db sh -c 'MYSQL_PWD="$MARIADB_PASSWORD" mariadb -u"$MARIADB_USER" "$MARIADB_DATABASE" -N -B -e "$1"' sh "$1"
}

is_installed() { in_ps test -f app/config/parameters.php 2>/dev/null; }

# Fetches the IRIOS Media module at IRIOS_MODULE_REF, builds its zip (with its own bin/package.sh) and copies it into
# the store. Prints nothing else; fails loudly.
fetch_irios_module() {
    local repo="${IRIOS_MODULE_REPO:-https://github.com/IRIOSMedia/iriosmedia-prestashop.git}"
    local ref="${IRIOS_MODULE_REF:-main}"
    mkdir -p build
    if [[ -n ${IRIOS_MODULE_PATH:-} ]]; then
        # A local checkout of the module, as it is (to try changes before they are pushed)
        say "IRIOS Media module (from $IRIOS_MODULE_PATH)"
        [[ -x $IRIOS_MODULE_PATH/bin/package.sh ]] || die "IRIOS_MODULE_PATH is not a checkout of the module."
        rm -rf "$IRIOS_MODULE_PATH/dist"
        (cd "$IRIOS_MODULE_PATH" && bin/package.sh 0.0.0-local) >/dev/null
        rm -rf build/module && mkdir -p build/module
        (cd build/module && unzip -q "$IRIOS_MODULE_PATH"/dist/*.zip)
        copy_irios_module "local"
        return
    fi
    say "IRIOS Media module ($ref)"
    if [[ -d build/iriosmedia-prestashop/.git ]]; then
        git -C build/iriosmedia-prestashop fetch --quiet --tags origin
    else
        rm -rf build/iriosmedia-prestashop
        git clone --quiet "$repo" build/iriosmedia-prestashop
    fi
    git -C build/iriosmedia-prestashop checkout --quiet --force "$ref"
    git -C build/iriosmedia-prestashop reset --quiet --hard "origin/$ref" 2>/dev/null || true
    local version
    version="$(git -C build/iriosmedia-prestashop describe --tags --always 2>/dev/null || echo dev)"
    rm -rf build/iriosmedia-prestashop/dist
    (cd build/iriosmedia-prestashop && bin/package.sh "${version#v}") >/dev/null
    rm -rf build/module && mkdir -p build/module
    (cd build/module && unzip -q ../iriosmedia-prestashop/dist/*.zip)
    copy_irios_module "$version"
}

copy_irios_module() {
    in_ps_root rm -rf /var/www/html/modules/iriosmedia
    docker compose cp build/module/iriosmedia prestashop:/var/www/html/modules/iriosmedia >/dev/null
    in_ps_root chown -R www-data:www-data /var/www/html/modules/iriosmedia
    echo "Module $1 copied into the store."
}

# Copies the cookie consent module of this repository (modules/cookieconsent) into the store, installs it the first
# time and enables it in every shop.
install_consent_module() {
    say "Cookie consent banner (Google Consent Mode v2)"
    in_ps_root rm -rf /var/www/html/modules/cookieconsent
    docker compose cp modules/cookieconsent prestashop:/var/www/html/modules/cookieconsent >/dev/null
    in_ps_root chown -R www-data:www-data /var/www/html/modules/cookieconsent
    if ! console prestashop:module list 2>/dev/null | grep -q 'cookieconsent.*installed'; then
        console prestashop:module install cookieconsent
    fi
    ps_script enable-module.php cookieconsent
}

clear_cache() {
    console cache:clear --no-warmup >/dev/null 2>&1 || in_ps_root rm -rf /var/www/html/var/cache/prod /var/www/html/var/cache/dev
    in_ps_root chown -R www-data:www-data /var/www/html/var
}
