# Running the store on AWS (EC2)

This guide is for whoever puts the store on a server in Amazon Web Services: a retailer who wants a test store next
to their real one, or a team that keeps a test store for the IRIOS Media module. It goes from an empty AWS account to
a store with HTTPS, and then covers updates, backups and monitoring.

You need an AWS account with permission to create EC2 instances, and one domain name per shop whose DNS records you
can change. In the examples, the domains are `shop.example.com` (Hummingbird) and `classic.shop.example.com`
(Classic): use your own.

The same steps work on any Linux server with Docker; only steps 1 to 4 are specific to AWS.

**Two ways to serve HTTPS.** Read this before step 2, because it changes the firewall and DNS steps:

- **Option 1: Let's Encrypt on the server** (`TLS_MODE=letsencrypt`, the default). The domains point straight to the
  server, and Caddy gets and renews the certificates by itself. Follow the guide as it is.
- **Option 2: behind Cloudflare** (`TLS_MODE=cloudflare-flexible`). The domains are in Cloudflare with its proxy on;
  Cloudflare serves HTTPS to shoppers and talks to the server over plain HTTP. Follow the guide, with the changes in
  [Behind Cloudflare](#behind-cloudflare) for steps 2, 4 and 7.

## 1. Choose the server size

PrestaShop needs much less than other platforms: no search engine of its own, only the database, Apache and PHP.

| Instance | vCPU / memory | When to use it |
|---|---|---|
| `t3.small` | 2 / 2 GB | One shop, a few people at a time. Add 2 GB of swap |
| `t3.medium` | 2 / 4 GB | **Recommended**: two shops (Hummingbird and Classic), or several people testing at once |

T3 instances run on CPU credits. Keep the default **Unlimited** credits (EC2 → the instance → **Actions → Instance
settings → Change credit specification**), so the first installation does not slow to a crawl halfway.

## 2. Launch the instance

1. In the AWS console, open **EC2** and choose the region closest to your shoppers (top right).
2. **Launch instances**. **Name**: for example `prestashop-test-store`.
3. **Application and OS Images**: **Ubuntu Server 24.04 LTS** or **26.04 LTS**, 64-bit (x86).
4. **Instance type**: the one you chose in step 1.
5. **Key pair**: one you have, or **Create new key pair** (ED25519, `.pem`), and keep the file safe.
6. **Network settings → Edit → Create security group**, with these inbound rules:

   | Type | Port | Source | Why |
   |---|---|---|---|
   | SSH | 22 | **My IP** | Only you can connect to the server |
   | HTTP | 80 | Anywhere | Let's Encrypt checks the domain here; Caddy redirects visitors to HTTPS |
   | HTTPS | 443 | Anywhere | The store |

   Behind Cloudflare, HTTP is open to Cloudflare only and HTTPS is not needed ([Behind Cloudflare](#behind-cloudflare)).
7. **Configure storage**: **30 GiB**, **gp3**.
8. **Launch instance**.

## 3. Give it a fixed IP address

An Elastic IP keeps the same address when the instance is stopped and started, so the DNS records keep working: EC2 →
**Elastic IPs** → **Allocate Elastic IP address**, then **Actions → Associate Elastic IP address** with your instance.
In this guide it appears as `203.0.113.10`.

## 4. Point the domains to it

Create one **A record** per shop, pointing to the Elastic IP:

| Name | Type | Value |
|---|---|---|
| `shop.example.com` | A | `203.0.113.10` |
| `classic.shop.example.com` | A | `203.0.113.10` |

Check them from your computer (`dig +short shop.example.com` must answer the Elastic IP) before going on.

## 5. Prepare the server

```bash
ssh -i ~/Downloads/my-key.pem ubuntu@203.0.113.10
sudo apt-get update && sudo apt-get -y upgrade
sudo apt-get install -y git unzip zip rsync tmux
```

**Swap**, disk space the system uses as extra memory when it runs out (required on 2 GB, a cheap safety net on 4 GB):

```bash
sudo fallocate -l 2G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

## 6. Install Docker

Docker's official commands for Ubuntu (docs.docker.com, "Install Docker Engine on Ubuntu"):

```bash
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker "$USER"
exit
```

Connect again, and check it with `docker compose version`. If `apt-get update` says Docker's repository has no
`Release` file for your Ubuntu version, use the previous LTS name (for example `noble`) in
`/etc/apt/sources.list.d/docker.list` until Docker publishes yours.

## 7. Get the repository and fill in the settings

```bash
git clone https://github.com/IRIOSMedia/iriosmedia-prestashop-app.git
cd iriosmedia-prestashop-app
cp .env.example .env
nano .env
chmod 600 .env
```

Change at least:

| Setting | Value |
|---|---|
| `SHOP_DOMAIN` | The Hummingbird shop's domain, for example `shop.example.com` |
| `CLASSIC_DOMAIN` | The Classic shop's domain, or empty for one shop |
| `TLS_MODE` | `letsencrypt`, or `cloudflare-flexible` behind Cloudflare |
| `ACME_EMAIL` | Your email, for Let's Encrypt (not used behind Cloudflare) |
| `ADMIN_PATH` | The back office folder, hard to guess, for example `admin_7f3k9` |
| `ADMIN_EMAIL` | The back office user's email |
| `DB_PASSWORD`, `DB_ROOT_PASSWORD` | Each one the output of `openssl rand -hex 24` |

**Password protection** (recommended for a test store): choose a user name and make the hash of a password with
`docker compose run --rm --no-deps caddy caddy hash-password`. Put both in `.env`, the hash between single quotes:

```dotenv
BASIC_AUTH_USER=preview
BASIC_AUTH_HASH='$2a$14$...the hash...'
```

## 8. Run the setup

Inside `tmux`, so it keeps going if your SSH connection drops (`tmux attach -t setup` to see it again):

```bash
tmux new -s setup
bin/setup.sh
```

The first run takes about 10 minutes. At the end it prints the addresses and the back office password, also kept in
`admin-password.txt` (readable only by you): save it in your password manager, then delete that file.

## 9. Check HTTPS

```bash
curl -sI https://shop.example.com/ | head -n 1          # 200, or 401 with password protection
curl -sI https://shop.example.com/irios-sw | head -n 1   # 404 until push is set up, then 200
```

With `TLS_MODE=letsencrypt`, Caddy renews the certificates by itself; keep ports 80 and 443 open and the DNS records
in place.

## 10. Updates, backups and monitoring

- **Updates:** `bin/update.sh module` and `bin/update.sh images` ([Updating](../README.md#updating)). System updates:
  `sudo apt-get update && sudo apt-get -y upgrade && sudo reboot`; the store comes back by itself.
- **Backups:** `bin/backup.sh` keeps a backup in `backups/` on the server. Copy them somewhere else too, for example
  to an S3 bucket with `aws s3 sync backups/ s3://<bucket>/backups/` from an instance role that can only write there,
  or take daily snapshots of the disk with EC2 → **Lifecycle Manager**.
- **Monitoring:** `docker compose ps`, `docker compose logs --since 1h prestashop caddy`, `df -h /` (under 80 %) and
  `free -h`. In EC2, an alarm on "Status check failed" with the action **Recover** brings the server back on a
  hardware problem.

## Behind Cloudflare

With `TLS_MODE=cloudflare-flexible`, Cloudflare serves HTTPS to shoppers with its own certificate and talks to the
server over plain HTTP (SSL/TLS mode **Flexible**). Caddy listens only on port 80, trusts Cloudflare's address ranges
(`docker/caddy/cloudflare-ips.caddy`), takes the shopper's IP address from `CF-Connecting-IP`, and tells PrestaShop
that the request was HTTPS, so it keeps `https://` links without redirecting in a loop. Flexible leaves the stretch
between Cloudflare and the server unencrypted: acceptable for a test store with test data.

What changes in the steps above:

- **Step 2:** open HTTP (80) only to each of Cloudflare's ranges (https://www.cloudflare.com/ips/); 443 is not
  needed. `bin/cloudflare-ips.sh` prints the current ranges and updates Caddy's copy (then `docker compose restart
  caddy`). Docker publishes ports outside the server's own firewall, so the security group is where to restrict them.
- **Step 4:** create the A records in Cloudflare with **Proxy status: Proxied** (orange cloud).
- **Step 7:** `TLS_MODE=cloudflare-flexible`.

In Cloudflare, for the domain: **SSL/TLS → Overview**: Flexible; **Edge Certificates**: **Always Use HTTPS** on;
**Speed → Optimization**: **Rocket Loader** off (it delays the page's JavaScript and breaks consent, events and ads);
**Caching**: leave the defaults, which do not cache HTML pages (never "Cache Everything": one shopper's page would be
served to another).
