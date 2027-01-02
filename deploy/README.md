# Production

Pingap (80/443, TLS) → Puma/Rails → PostgreSQL 19.0, Valkey, Mailpit, backup worker, all via `deploy/docker-compose.prod.yml`. Only Pingap publishes ports; everything else stays on the private network.

## First setup on a VPS

1. Point DNS at the host; allow TCP 22, 80, 443.
2. `cp .env.production.example .env.production`; set unique `POSTGRES_PASSWORD` and `VALKEY_PASSWORD` (`openssl rand -hex 32`), `PUBLIC_SITE_URL`, `ADMIN_EMAIL`, SMTP settings.
3. Put the existing Rails master key in `deploy/secrets/master.key` (a new key cannot decrypt the credentials).
4. Put the certificate chain and key in `deploy/ssl/cert.pem` and `deploy/ssl/key.pem`.
5. `sh deploy/vps.sh` (validates config, builds, runs migrations, and swaps the app container with no downtime: a temporary `web_standby` serves visitors while `web` is replaced, see `deploy/roll_web.sh`).

Fresh production databases get no sample accounts unless `SEED_ADMIN_PASSWORD` and `SEED_USER_PASSWORD` are set.

## Updating

Push to `main`, then on the server, as root:

```sh
sh /opt/reliefdb/deploy/deploy.sh
```

It snapshots the database first (keeping the newest 3 snapshots in `deploy/backup/`), fetches the latest `main` from GitHub with a read-only deploy key into `/opt/reliefdb-src.git`, copies it into `/opt/reliefdb` (with `--delete`, since production eager-loads `lib/` and removed files must not linger) and runs `deploy/vps.sh`, which also removes Docker build cache and images unused for 7 days. Deploys come only from GitHub; nothing is copied from a dev machine. Only one deploy runs at a time. One-time setup of the deploy key: `deploy/setup_github_source.sh`. The dev-machine scripts that reach the server (diagnostics, data fixes) read its address and SSH key from `deploy/host.env`, which is not in git: copy `deploy/host.env.example`.

Inspect: `docker compose --env-file .env.production -f deploy/docker-compose.prod.yml ps` (or `logs --tail=100 web`).

## Server upkeep

- **Docker and Ubuntu updates**: Docker updates restart every container and kernel updates need a reboot, so do both together at a quiet hour (about 80 seconds offline on 2027-01-02). Take a snapshot first (see Data tasks), then as root:

  ```sh
  apt-get update
  apt-get install --only-upgrade docker-ce docker-ce-cli containerd.io docker-compose-plugin
  reboot
  ```

  All containers come back on their own. Then check `docker ps`, `swapon --show` and the site. `/var/run/reboot-required` exists when Ubuntu is waiting for a reboot.
- **Swap**: keep at least twice the memory. `deploy/add_swap.sh` brings the total to `SWAP_GB` (default 8) without turning off the swap in use.

## Configuration

| Variable | Purpose |
| --- | --- |
| `PUBLIC_SITE_URL` | HTTPS origin; links, canonical URLs, allowed host; legacy-domain links in content are rewritten to it |
| `SITE_HOST_ALIASES` | Other names the site answers to, comma separated; they redirect (308) to the same path on `PUBLIC_SITE_URL` |
| `ADMIN_EMAIL` | Public contact ("email us" links); the sender too when `MAIL_FROM` is blank |
| `MAIL_FROM` | Sender of account emails (`noreply@reliefdb.org`) |
| `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` | Mail (`mailpit` / `1025` for the bundled catcher) |
| `MAILPIT_API_URL` | Admin sent-mail view (default `http://mailpit:8025`) |
| `GA_MEASUREMENT_ID` | Optional Google Analytics 4 |
| `GTM_CONTAINER_ID` | Optional Google Tag Manager container (`GTM-…`), loaded after cookie consent |
| `WEBMCP_ORIGIN_TRIAL_TOKEN` | Optional Chrome origin trial token enabling the WebMCP agent tools (`search_relief_facilities`, `search_available_supplies`) |
| `LEGACY_SECRET_KEY_BASE`, `LEGACY_SHA1_PEPPER` | Verifying pre-bcrypt passwords |

Site name, contact and donate details, quick links and the announcement banner are edited in **Admin → Site settings**, not env.

## TLS

The site's address is `reliefdb.org` (A records for `@` and `www` point at the server). `www.reliefdb.org` redirects to it (`SITE_HOST_ALIASES`).

One Let's Encrypt certificate covers `reliefdb.org` and `www.reliefdb.org`; it lives in `deploy/ssl/cert.pem` and `deploy/ssl/key.pem`. The droplet renews it with certbot (standalone): hooks in `/etc/letsencrypt/renewal-hooks/{pre,deploy,post}/reliefdb.sh` stop Pingap, copy the new certificate into `deploy/ssl/` (`deploy/certbot_deploy_hook.sh`), and start Pingap. Check with `certbot certificates`; test renewal with `certbot renew --dry-run`.

The site is HTTPS-only: port 80 serves nothing but a `308` redirect to HTTPS, Rails forces SSL and sends HSTS (one year, subdomains), and cookies are `Secure`. Keep port 80 open: certbot renews through it and typed `http://` addresses need the redirect. HSTS preload is deliberately not used: it is hard to undo once browsers ship it.

TLS 1.2 is the oldest version accepted, and 1.3 is used when the browser has it: `tls_min_version` in `deploy/pingap/production.toml`, and **Minimum TLS Version** at Cloudflare (SSL/TLS → Edge Certificates), which answers visitors while the site is behind it.

## Mail

DigitalOcean blocks outbound SMTP (25/465/587), so account mail goes through **Mailjet** on port 2525: sign-up verification, password reset and account-deactivated notices, each as plain text plus an HTML version in the email theme (Admin → Site settings → Theme).

- `.env.production`: `SMTP_ADDRESS=in-v3.mailjet.com`, `SMTP_PORT=2525`, `SMTP_USERNAME`/`SMTP_PASSWORD` = Mailjet API key/secret key, `MAIL_FROM=noreply@reliefdb.org` (the sender) and `ADMIN_EMAIL=info@reliefdb.org` (the public contact in "email us" links). Change them, then redeploy (`sh /opt/reliefdb/deploy/deploy.sh` on the server): the app reads them at start.
- Sending domain `reliefdb.org` is validated in Mailjet; its DNS has DKIM (`mailjet._domainkey`), DMARC (`p=none`) and an MX for the registrar's email. SPF is checked against Mailjet's own bounce domain, so reliefdb.org's SPF records don't affect Mailjet mail.
- Admin → Announcements sends occasional emails to users, a few at a time within **Emails per day** (Admin → Site settings, 150 by default) so password resets keep room in the free plan's 200 a day.
- Mailjet adds its own `List-Unsubscribe` header to every email and replaces ours, so mail programs' Unsubscribe button goes to Mailjet. Mailjet reports those unsubscribes, spam reports and hard bounces to `/mailjet/events/<MAILJET_EVENTS_SECRET>`, which turns off all but account emails for that person. Set `MAILJET_EVENTS_SECRET` (`openssl rand -hex 32`), redeploy, then register once: `docker compose ... exec web bin/rails mailjet:register_events`. Every email carries `X-MJ-CustomID: reliefdb...`, so reports about other sites' emails on the same Mailjet account are ignored.
- Mailpit (`SMTP_ADDRESS=mailpit`, `SMTP_PORT=1025`) catches mail instead, for testing; **Admin → Sent mail** shows only what Mailpit caught, so it is empty while Mailjet delivers. Check Mailjet's activity log for delivered mail.

## Backups

- Database nightly 02:00 UTC; app folder Sundays 03:00 UTC; also on first start and after downtime.
- **Admin → Backups**: download, or request a backup now (the worker picks up requests within a minute; one pending request per type).
- Retention 30 days, always keeping the latest 5 of each type. The web app mounts backups read-only.
- Copy backups off-host. Restore a dump with `pg_restore --no-owner --no-acl` into a new empty database and verify before switching.

## Data tasks

Take a snapshot before any data change and dry-run first:

```sh
C="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
$C exec -T db pg_dump -U relief_user -Fc relief_production > deploy/backup/pre-change-$(date -u +%Y%m%dT%H%M%SZ).dump
```

| Task | Command |
| --- | --- |
| Import a legacy `pg_dump` (fresh database only) | `sh deploy/import_legacy.sh deploy/backup/<file>.dump` |
| Geocode facilities without coordinates | `$C exec web bin/rails geocode:missing` (or `geocode:export` / `FILE=… geocode:import`). Address, then city, then state or country; about one lookup per second, so run it detached (`exec -d`) for large batches. A deploy restarts `web` and stops it; run it again to continue. |
| Legacy "Support for Named Disaster" items → campaigns | `$C exec -e DRY_RUN=1 web bin/rails campaigns:convert_legacy_items` |
| Repair legacy text encoding | `$C exec -e DRY_RUN=1 web bin/rails text:repair_encoding` |
| Password migration status | `$C exec web bin/rails passwords:migration_status` |
| Delete trash older than 30 days now (`web` does it daily on its own; `TRASH_PURGE_SCHEDULER=0` turns that off) | `$C exec web bin/rails trash:purge` |
| Read new access log lines into Admin › Visitor stats now (`web` does it every 5 minutes; `VISITOR_STATS_SCHEDULER=0` turns that off) | `$C exec web bin/rails stats:ingest` |
| Count the kept access logs (30 days) again with the current rules, replacing the visits of those days; the 5-minute import waits meanwhile | `$C exec web nice bin/rails stats:rebuild` |
| Give back the space the visitor stats tables hold after many rows were deleted (a rebuild or bot cleanup); the import and the stats page wait while it runs | `sh deploy/compact_stats.sh` |

After importing newer legacy data, re-run the geocode, campaign and text tasks (all are safe to repeat).

### Map positions outside their state or country

Fixes facilities placed outside their own state or country: swapped latitude/longitude, a wrong state when ZIP and position agree on another state, 6915 Petit-Goâve, and old lookups of a blank or "Statewide" city ("LA" read as Los Angeles). The rest are cleared and looked up again at one request a second. Every change goes into the facility's history, under the first admin or `HISTORY_USER=<login>`. Take a snapshot first (above).

```sh
$C exec -T web bin/rails map_positions:report > deploy/backup/map-positions-before.csv  # count, plus CSV of the problems
$C exec web bin/rails map_positions:fix                                                  # dry run: lists every change
$C exec -e APPLY=1 web bin/rails map_positions:fix                                       # apply; a few minutes
$C exec -e APPLY=1 -e ONLY=6232,9488 web bin/rails map_positions:fix                     # apply to some facilities only
$C exec -T web bin/rails map_positions:report > deploy/backup/map-positions-after.csv   # expect 0
```

`GEOCODE=0` skips the new lookups; `geocode:missing` does them later, and also finishes them if the run is interrupted. The map shows the changes within an hour. Imported accounts: see [USER_MIGRATION.md](USER_MIGRATION.md).

## Logs

Every service logs to journald under its container name, so its logs outlive restarts, deploys that replace the container, and reboots (the journal is kept in /var/log/journal and capped by journald): `journalctl -t deploy-web-1 --since "2 days ago"`, likewise `deploy-db-1`, `deploy-pingap-1`, `deploy-valkey-1`, `deploy-backups-1`, `deploy-mailpit-1` and the deploy standby `deploy-web_standby-1`. `docker logs` still reads the current container.

- Rails: `info`, each line `2026-10-14T05:53:33.967Z INFO [request-id] …` (UTC).
- Pingap access log (HTTPS): one JSON object a line in the `pingap_logs` volume, a file a day (`access.log.YYYY-MM-DD`, UTC) kept 30 days. Each line has the UTC time, the visitor's IP, the connection's own address (`remote`: a Cloudflare address when the site is behind Cloudflare), host, method, URI, status, size, latency, the connection's [JA4](https://github.com/FoxIO-LLC/ja4) TLS fingerprint, User-Agent, Referer, Accept-Language, the request headers browsers send differently (Accept, Sec-CH-UA, Sec-CH-UA-Mobile, Sec-CH-UA-Platform, Sec-Fetch-Site/Mode/User/Dest, Upgrade-Insecure-Requests, Priority), X-Requested-With, Sec-Purpose and the response type. Read it with `$C exec pingap tail -f /var/log/pingap/access.log.$(date -u +%F)`.
- Client fingerprint (`ClientFingerprint`, the Clients panel of Admin › Visitor stats and the diagnose scripts): the JA4 when the visitor connected directly, which names their TLS software whatever the User-Agent says; behind Cloudflare the JA4 is Cloudflare's, so a hash of those browser headers (`h_…`) instead. It is chosen per line from `remote`, so nothing changes when the site moves on or off Cloudflare. Directly connected handshakes without ALPN are not counted as people.
- Admin › Visitor stats: `web` reads that log (mounted read-only at `/pingap-logs`) every 5 minutes into visits and page views (`VisitorLogIngest`), keeping no IP addresses or user agents, for 400 days. Dates are in `STATS_TIME_ZONE` (default Eastern Time).

## Public MCP endpoint

`POST /mcp` is a public, read-only MCP server (Streamable HTTP, stateless; official `mcp` gem) with the same three searches as the WebMCP tools and `/api`. No sign-in. Limits, cheapest first:

- Pingap `[locations.mcp]`: body up to 32 KB, 60 calls a minute and 4 at once per address, 20 in progress in total.
- Rails (`McpController`, counters in Valkey): 30 a minute and 1,000 a day per address, 600 a minute for everyone together; typed places (`near`) 10 a minute per address and 40 for everyone, since they may go to OpenStreetMap Nominatim (`AgentLimits`).
- Admin › Settings › Agent access turns it off (404) without a deploy.

Admin › Activity shows calls per tool and client for 30 days (`agent_calls`, also `/api`; no addresses), the Rails log has one `[mcp] <tool> client=… ms=…` line a call, errors go to the Rails error reporter, and search words appear under Top searches. Refused calls answer 429 with `Retry-After: 60`.

## Notes

- PostgreSQL 19 uses the `postgres19_data` volume. A new major version needs a new volume: after copying the code, run `sh deploy/upgrade_postgres.sh` (dump, restore, row-count check; the old volume stays for rollback), then `sh deploy/vps.sh`, which refuses to deploy while the running database is on another major version.
- Pingap has no LTS branch; its version is pinned (0.20.0, upgraded 2027-01-02, the day after it came out, on request, after `pingap -t` against both configs and a side-by-side run with 0.19.0). Dependencies follow LTS where available, wait two weeks after a release unless there's a reason not to, and must stay permissively licensed.
