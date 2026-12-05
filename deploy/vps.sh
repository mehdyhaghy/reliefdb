#!/bin/sh
# Run from a checked-out repository on any Docker host, including a Droplet.
set -eu
cd "$(dirname "$0")/.."
for file in .env.production deploy/secrets/master.key deploy/ssl/cert.pem deploy/ssl/key.pem; do
  if [ ! -s "$file" ]; then
    echo "Missing $file. See deploy/README.md." >&2
    exit 1
  fi
done
# The app container runs as UID 1000 and must be able to read the mounted master key.
if [ "$(id -u)" = 0 ]; then
  chown 1000:1000 deploy/secrets/master.key
  chmod 600 deploy/secrets/master.key
fi
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml config --quiet
# A new PostgreSQL major version starts on a new, empty volume; never deploy onto it before the data is moved.
want=$(sed -n 's/^ *image: postgres:\([0-9]*\).*/\1/p' deploy/docker-compose.prod.yml | head -1)
db=$(docker compose --env-file .env.production -f deploy/docker-compose.prod.yml ps -q db 2>/dev/null || true)
have=$([ -n "$db" ] && docker exec "$db" sh -c 'echo $PG_MAJOR' 2>/dev/null || true)
if [ -n "$have" ] && [ "$have" != "$want" ]; then
  echo "The database runs PostgreSQL $have but deploy/docker-compose.prod.yml wants $want. Run sh deploy/upgrade_postgres.sh first." >&2
  exit 1
fi
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml run --rm --no-deps pingap pingap --conf /opt/pingap/production.toml --test
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml build
# Swap the app container without downtime, then bring everything else up to date.
sh deploy/roll_web.sh --env-file .env.production -f deploy/docker-compose.prod.yml
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml up -d --wait
# Pingap's config is a single mounted file; a deploy replaces that file, which the running
# container cannot see. Recreate Pingap only when its config actually changed.
running_conf=$(docker compose --env-file .env.production -f deploy/docker-compose.prod.yml exec -T pingap cat /opt/pingap/production.toml 2>/dev/null | sha256sum)
if [ "$running_conf" != "$(sha256sum < deploy/pingap/production.toml)" ]; then
  echo "Pingap config changed; restarting the proxy."
  docker compose --env-file .env.production -f deploy/docker-compose.prod.yml up -d --force-recreate --no-deps --wait pingap
fi
# IP-to-country ranges for the map's starting country; refreshed monthly, never blocks a deploy.
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml exec -T web bin/rails ip_country:update_if_stale ||
  echo "Warning: IP country ranges were not updated." >&2
# Housekeeping: build cache and images unused for 7 days are removed, so they never pile up
# (images of running containers are always kept).
docker builder prune -f --filter until=168h >/dev/null || true
docker image prune -af --filter until=168h >/dev/null || true
