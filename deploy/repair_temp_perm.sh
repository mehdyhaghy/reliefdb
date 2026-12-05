#!/bin/sh
# Bug bash 261020-003 on reliefdb.org: sets back to Unknown the "Temporary" the facility form chose by
# itself, after a database snapshot (restore with pg_restore if needed). Preview first with DRY_RUN=1.
# From a dev machine: DRY_RUN=1 sh deploy/repair_temp_perm.sh, then sh deploy/repair_temp_perm.sh
set -eu
. "$(dirname "$0")/host.sh"
ssh -i "$SSH_KEY" "$HOST" "DRY_RUN='${DRY_RUN:-}' HISTORY_USER='${HISTORY_USER:-}'" 'sh -s' <<'REMOTE'
set -eu
cd /opt/reliefdb
C="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
APPLY=1
if [ "$DRY_RUN" = "1" ]; then APPLY=0; else
  f=deploy/backup/pre-temp-perm-$(date -u +%Y%m%dT%H%M%SZ).dump
  $C exec -T db pg_dump -U relief_user -Fc relief_production > "$f"
  echo "Snapshot: $f ($(du -h "$f" | cut -f1))"
fi
$C exec -T -e APPLY="$APPLY" -e HISTORY_USER="$HISTORY_USER" web bin/rails facilities:repair_temp_perm 2>&1 | grep -v " INFO "
REMOTE
