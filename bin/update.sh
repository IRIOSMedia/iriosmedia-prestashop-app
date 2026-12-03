#!/usr/bin/env bash
# Updates a part of the store, with a backup first (bin/backup.sh):
#
#   bin/update.sh module     the IRIOS Media module, to IRIOS_MODULE_REF of its repository (main by default, or a tag)
#   bin/update.sh images     the database and Caddy images (docker compose pull)
#
# PrestaShop itself is not updated here: its code lives in the prestashop volume, so a new PS_IMAGE does not change an
# installed store. Update it from the back office with PrestaShop's Update Assistant module (README.md, Updating).
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "$0")/lib.sh"
load_env

what="${1:-}"
case "$what" in
    module)
        is_installed || die "PrestaShop is not installed here yet: run bin/setup.sh first."
        bin/backup.sh
        say "Maintenance mode on"
        sql "UPDATE ps_configuration SET value = '0' WHERE name = 'PS_SHOP_ENABLE'" >/dev/null
        trap 'sql "UPDATE ps_configuration SET value = '"'"'1'"'"' WHERE name = '"'"'PS_SHOP_ENABLE'"'"'" >/dev/null; echo "Maintenance mode off"' EXIT
        fetch_irios_module
        console prestashop:module upgrade iriosmedia
        clear_cache
        ;;
    images)
        bin/backup.sh
        say "Pulling the images"
        docker compose pull db caddy
        docker compose up -d db caddy
        ;;
    *)
        die "Usage: bin/update.sh module|images"
        ;;
esac
say "Updated: $what"
