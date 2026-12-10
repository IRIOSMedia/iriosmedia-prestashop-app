# PrestaShop test store with IRIOS Media

A PrestaShop store with its sample data and the [IRIOS Media module](https://github.com/IRIOSMedia/iriosmedia-prestashop),
ready to run with Docker on your computer or on a server. It is for retailers who want to try IRIOS Media before
installing it in their real store, and for testing the module against a real PrestaShop.

It is also a worked example: every step it takes to set up the module is written down here or in
[docs/irios-media.md](docs/irios-media.md), so you can repeat them in your own store.

## What you get

- **PrestaShop 9** (`prestashop/prestashop:9.2.1-apache`, the official image) with its sample data: clothes,
  accessories and art, with combinations, brands and customers.
- **Two shops** (PrestaShop's multistore), each at its own domain and with the same catalog: one with the
  **Hummingbird** theme (PrestaShop 9's default) and one with the **Classic** theme (PrestaShop 8's). Set
  `CLASSIC_DOMAIN` empty for one shop only.
- **Two languages**, English and Spanish by default (`LANGUAGES` in `.env`).
- **The IRIOS Media module**, installed from its repository (the `main` branch, or a release tag), left off until you
  fill in its settings.
- **A cookie banner with Google Consent Mode v2**, as most real stores have: the `cookieconsent` module of this
  repository shows [CookieConsent](https://github.com/orestbida/cookieconsent) and sends the shopper's choice to
  `dataLayer`, where the IRIOS Media module reads it. "Cookie preferences", at the bottom of every page, changes it.
- **HTTPS** with [Caddy](https://caddyserver.com/): Let's Encrypt certificates, behind Cloudflare, Caddy's own
  certificates, or plain HTTP on your computer.
- **Password protection** (optional) in front of the whole store, with the paths IRIOS Media needs left open.
- **Never indexed**: every response carries `X-Robots-Tag: noindex, nofollow` and `/robots.txt` asks crawlers to stay
  away, with or without password protection, so the sample store never shows up in search results.
- **Scripts** to install, update, back up and restore.

## Requirements

- Docker with the Compose plugin, `git`, `unzip`, `zip` and `rsync`.
- For a server: 2 GB of memory (4 GB with two shops) and 30 GB of disk. [docs/aws.md](docs/aws.md) goes through it on
  AWS, step by step.
- A domain per shop pointing to the server, for HTTPS (push notifications need it).

## Quick start on your computer

```bash
git clone https://github.com/IRIOSMedia/iriosmedia-prestashop-app.git
cd iriosmedia-prestashop-app
cp .env.example .env
```

In `.env`, set:

```dotenv
SHOP_DOMAIN=hummingbird.localhost
CLASSIC_DOMAIN=classic.localhost
TLS_MODE=http
HTTP_PORT=8091
ADMIN_PATH=admin_local
ADMIN_EMAIL=you@example.org
DB_PASSWORD=<openssl rand -hex 24>
DB_ROOT_PASSWORD=<openssl rand -hex 24>
```

Then:

```bash
bin/setup.sh
```

The first run takes about 10 minutes. The shops are at http://hummingbird.localhost:8091 and
http://classic.localhost:8091 (browsers send `*.localhost` to your own computer), and the back office at
http://hummingbird.localhost:8091/admin_local/. The script prints the back office password once, and also keeps it in
`admin-password.txt` (readable only by you): save it in your password manager, then delete that file.

## Deploy on a server

Follow [docs/aws.md](docs/aws.md). On any Linux server with Docker, steps 5 to 9 of that guide are the same.

## Connect to IRIOS Media

[docs/irios-media.md](docs/irios-media.md): the module's settings for each shop, the home page placements, and the
Webservice key for the IRIOS Media sync service.

## Everyday commands

| For | Command |
|---|---|
| The containers' state | `docker compose ps` |
| The logs | `docker compose logs --since 1h prestashop caddy` |
| PrestaShop's console | `docker compose exec -u www-data prestashop php bin/console <command>` (always as `www-data`: run as root, it leaves the cache unwritable for the web server) |
| Clear PrestaShop's cache | `docker compose exec -u www-data prestashop php bin/console cache:clear` |
| Stop and start the store | `docker compose stop` / `docker compose start` |

## Updating

| What | How |
|---|---|
| The IRIOS Media module | `bin/update.sh module`: takes a backup, puts the shops in maintenance, gets `IRIOS_MODULE_REF` of the module's repository (`main`, or a tag such as `1.0.0`), builds and copies it, and runs PrestaShop's module upgrade |
| The database and Caddy images | `bin/update.sh images` |
| PrestaShop | From the back office, with PrestaShop's **Update Assistant** module (Modules → Module Manager), after a backup. A new `PS_IMAGE` does not update an installed store: its code lives in the `prestashop` volume |
| This repository | `git pull`, then `bin/setup.sh` (safe to run again) |

To try changes of the module that are not pushed yet, set `IRIOS_MODULE_PATH` in `.env` to a local checkout of it:
`bin/setup.sh` and `bin/update.sh module` then build it from there.

## Backups and restore

`bin/backup.sh` puts a backup in `backups/<date and time>/`: the database, the images, and PrestaShop's configuration
(with its secret keys), modules and themes. The folder holds passwords and keys: keep it private.

`bin/restore.sh backups/<date and time>` replaces the store with a backup (it asks you to type `restore` first). On a
new server, run `bin/setup.sh` first, with the same domains in `.env`, then restore.

To back up every night and keep two weeks (`crontab -e`):

```cron
0 2 * * * cd /home/ubuntu/iriosmedia-prestashop-app && mkdir -p backups && bin/backup.sh >> backups/backup.log 2>&1 && find backups -mindepth 1 -maxdepth 1 -type d -mtime +14 -exec rm -rf {} +
```

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `bin/setup.sh` stops at "PrestaShop did not finish installing" | See `docker compose logs prestashop`. A first install that failed halfway leaves a half-filled database: `docker compose down -v` deletes everything (all the store's data) and you can start again |
| Redirect loop, or links with `http://` behind Cloudflare | `TLS_MODE` is not `cloudflare-flexible`. Set it and run `bin/setup.sh` again |
| The back office says the cache folder is not writable | PrestaShop's console was run as root. `docker compose exec prestashop chown -R www-data:www-data var` |
| The Classic shop shows the Hummingbird theme, or the other way round | Each shop has its own theme: in the back office, choose the shop at the top, then Design → Theme & Logo |
| The sync service gets 401 | The Webservice key, or its permission on `iriosmedia`, see [docs/irios-media.md](docs/irios-media.md) |

## Security notes

- `.env`, `admin-password.txt` and `backups/` hold secrets. They are git-ignored; keep them readable only by you.
- The back office folder (`ADMIN_PATH`) should be hard to guess. With password protection on, the back office asks
  for both passwords.
- Password protection leaves open what IRIOS Media needs: `/api/*` and `/webservice/*` (the sync service, which
  PrestaShop authenticates with its Webservice key), `/irios-sw` (the push service worker, which browsers check
  without the password) and `/img/*` (the product images IRIOS Media shows).
- This is a test store: it runs PrestaShop's sample data, and its database is not tuned for real traffic.

## Repository layout

| Path | What it is |
|---|---|
| `docker-compose.yml` | The containers: MariaDB, PrestaShop and Caddy |
| `.env.example` | Every setting, with comments |
| `bin/setup.sh` | Installs the store, or brings it in line with `.env` |
| `bin/update.sh`, `bin/backup.sh`, `bin/restore.sh` | Updates, backups and restore |
| `bin/cloudflare-ips.sh` | Updates Caddy's copy of Cloudflare's address ranges |
| `bin/lib.sh` | Helpers shared by the scripts |
| `docker/caddy/` | Caddy's configuration, one file per `TLS_MODE` |
| `docker/prestashop/configure.php` | Sets the addresses, HTTPS, languages and the second shop inside PrestaShop |
| `docker/prestashop/enable-module.php` | Enables a module, and its hooks, in every shop |
| `modules/cookieconsent/` | The cookie banner module: Google Consent Mode v2 default in the page head, the banner, and the consent update with the shopper's choice. It includes CookieConsent 3.3.1 (MIT, `views/js/vendor/LICENSE-cookieconsent`) |
| `docs/` | AWS and IRIOS Media guides |

## License

GPL-2.0-or-later. See [LICENSE](LICENSE). CookieConsent, in `modules/cookieconsent/views/*/vendor/`, is © Orest Bida
under the MIT License ([its license](modules/cookieconsent/views/js/vendor/LICENSE-cookieconsent)).
