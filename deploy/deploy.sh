#!/bin/sh
# Deploys reliefdb.org. Run it by hand on the server, as root:
#   sh /opt/reliefdb/deploy/deploy.sh
# Snapshots the database (keeping the newest 3), fetches the latest main from GitHub with the
# server's read-only deploy key, puts it in /opt/reliefdb (deploy/fetch_github_source.sh) and runs
# deploy/vps.sh from that new copy. Nothing comes from a dev machine: push to main first.
set -eu
app=/opt/reliefdb
src=/opt/reliefdb-src.git
repo=${REPO:-git@github-reliefdb:mehdyhaghy/reliefdb.git}

# One deploy at a time.
exec 9>/run/reliefdb-deploy.lock
flock -n 9 || { echo "Another deploy is running." >&2; exit 1; }

cd "$app"
compose="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
echo "Snapshotting the production database..."
snapshot=deploy/backup/pre-change-$(date -u +%Y%m%dT%H%M%SZ).dump
$compose exec -T db pg_dump -U relief_user -Fc relief_production > "$snapshot"
ls -la "$snapshot"
# Keep the newest 3 deploy snapshots; nightly backups cover anything older.
(cd deploy/backup && ls -1t pre-change-*.dump 2>/dev/null | tail -n +4 | xargs -r rm -f)

echo "Fetching the latest main from GitHub..."
[ -d "$src" ] || git init -q --bare "$src"
git -C "$src" fetch -q --force "$repo" +refs/heads/main:refs/heads/main
# The checkout and deploy steps run from the fetched main, so changes to them apply on this deploy.
git -C "$src" show main:deploy/fetch_github_source.sh | sh -s
sh deploy/vps.sh
echo "Deployed $(git -C "$src" log -1 --format='%h %s' main | cut -c1-100) from GitHub main."
