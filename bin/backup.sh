#!/usr/bin/env bash
# Backs up the store into backups/<date and time>/:
#   db.sql.gz      the database
#   img.tar.gz     the images (img/), without the generated thumbnails of the theme cache
#   config.tar.gz  app/config (database settings and PrestaShop's secret keys: without them, a restored store cannot
#                  read its encrypted data) and the installed modules
#
# The folder holds passwords and keys: keep it private. backups/ is git-ignored.
#   bin/backup.sh
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "$0")/lib.sh"
load_env

dir="backups/$(date +%Y-%m-%d-%H%M%S)"
umask 077
mkdir -p "$dir"

say "Database"
docker compose exec -T db sh -c 'MYSQL_PWD="$MARIADB_PASSWORD" mariadb-dump -u"$MARIADB_USER" --single-transaction --quick --routines --triggers --no-tablespaces "$MARIADB_DATABASE"' \
    | gzip > "$dir/db.sql.gz"

say "Images"
in_ps tar -czf - -C /var/www/html img > "$dir/img.tar.gz"

say "Configuration and modules"
in_ps tar -czf - -C /var/www/html app/config modules themes > "$dir/config.tar.gz"

du -sh "$dir"
echo "Backup ready: $dir"
