#!/usr/bin/env bash
# Restores a backup made by bin/backup.sh: the database, the images, app/config, the modules and the themes.
# Everything in the store now is replaced.
#
# On a new server, run bin/setup.sh first (with the same domains in .env), then restore.
#   bin/restore.sh backups/2026-01-31-020000
set -euo pipefail
# shellcheck source=bin/lib.sh
source "$(dirname "$0")/lib.sh"

dir="${1:-}"
[[ -n $dir && -f $dir/db.sql.gz ]] || die "Usage: bin/restore.sh backups/<date>  (a folder with db.sql.gz)"
load_env
is_installed || die "PrestaShop is not installed here yet: run bin/setup.sh first."

echo "This replaces the database, the images, the configuration and the modules of this store with the backup in $dir."
read -r -p "Type 'restore' to go on: " answer
[[ $answer == restore ]] || die "Nothing changed."

say "Database"
docker compose exec -T db sh -c 'MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb -uroot -e "DROP DATABASE IF EXISTS \`$MARIADB_DATABASE\`; CREATE DATABASE \`$MARIADB_DATABASE\`; GRANT ALL ON \`$MARIADB_DATABASE\`.* TO \`$MARIADB_USER\`@\`%\`;"'
gunzip -c "$dir/db.sql.gz" | docker compose exec -T db sh -c 'MYSQL_PWD="$MARIADB_PASSWORD" mariadb -u"$MARIADB_USER" "$MARIADB_DATABASE"'

say "Images, configuration and modules"
in_ps_root sh -c 'rm -rf /var/www/html/img && tar -xzf - -C /var/www/html' < "$dir/img.tar.gz"
in_ps_root sh -c 'tar -xzf - -C /var/www/html' < "$dir/config.tar.gz"
in_ps_root chown -R www-data:www-data /var/www/html/img /var/www/html/app/config /var/www/html/modules /var/www/html/themes

# The database settings are this server's (the backup may come from another one), and the addresses follow .env
in_ps_root sh -c "sed -i -E \"s/('database_password' => ')[^']*'/\\1\$DB_PASSWD'/\" /var/www/html/app/config/parameters.php"
ps_script configure.php "$PS_DOMAIN_WITH_PORT" "$( [[ -n ${CLASSIC_DOMAIN:-} ]] && host_with_port "$CLASSIC_DOMAIN" )" \
    "$PS_ENABLE_SSL" "${LANGUAGES:-en}"
clear_cache
echo "Restored from $dir."
