#!/bin/sh
# Updates reliefdb.org (droplet "ccc") to the latest main on GitHub: snapshots the database first,
# then the server fetches main from GitHub with its read-only deploy key, runs
# deploy/fetch_github_source.sh from that main, and runs deploy/vps.sh (migrations, zero-downtime
# swap). Nothing is copied from this machine; push to main first.
# Usage: sh deploy/update_ccc.sh   (DEPLOY_HOST and DEPLOY_SSH_KEY override deploy/host.env)
set -eu
cd "$(dirname "$0")/.."
. deploy/host.sh
SSH="ssh -i $SSH_KEY"
C='docker compose --env-file .env.production -f deploy/docker-compose.prod.yml'

echo "Snapshotting the production database..."
$SSH "$HOST" "cd /opt/reliefdb && f=deploy/backup/pre-change-\$(date -u +%Y%m%dT%H%M%SZ).dump && $C exec -T db pg_dump -U relief_user -Fc relief_production > \$f && ls -la \$f"
# Keep the newest 3 deploy snapshots; nightly backups cover anything older.
$SSH "$HOST" 'cd /opt/reliefdb/deploy/backup && ls -1t pre-change-*.dump 2>/dev/null | tail -n +4 | xargs -r rm -f'

echo "Fetching the latest main from GitHub on $HOST..."
$SSH "$HOST" 'src=/opt/reliefdb-src.git && { [ -d $src ] || git init -q --bare $src; } &&
  git -C $src fetch -q --force git@github-reliefdb:mehdyhaghy/reliefdb.git +refs/heads/main:refs/heads/main &&
  git -C $src show main:deploy/fetch_github_source.sh | sh -s'
$SSH "$HOST" 'cd /opt/reliefdb && sh deploy/vps.sh'
$SSH "$HOST" 'echo "Deployed $(git -C /opt/reliefdb-src.git rev-parse --short main) from GitHub main."'
