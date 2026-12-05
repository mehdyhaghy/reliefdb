#!/bin/sh
# Merges two campaigns on reliefdb.org, after a database snapshot (restore with pg_restore if needed).
# UMCOR (bug bash 261018-006): 1620 into 1519, named "UMCOR Relief Network". Preview first with DRY_RUN=1.
# From a dev machine: DRY_RUN=1 sh deploy/merge_campaigns.sh, then sh deploy/merge_campaigns.sh
set -eu
. "$(dirname "$0")/host.sh"
FROM=${FROM:-1620}
INTO=${INTO:-1519}
NAME=${NAME:-UMCOR Relief Network}
ssh -i "$SSH_KEY" "$HOST" "DRY_RUN='${DRY_RUN:-}' FROM='$FROM' INTO='$INTO' NAME='$NAME'" 'sh -s' <<'REMOTE'
set -eu
cd /opt/reliefdb
C="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
if [ "$DRY_RUN" != "1" ]; then
  f=deploy/backup/pre-merge-campaigns-$(date -u +%Y%m%dT%H%M%SZ).dump
  $C exec -T db pg_dump -U relief_user -Fc relief_production > "$f"
  echo "Snapshot: $f ($(du -h "$f" | cut -f1))"
fi
$C exec -T -e DRY_RUN="$DRY_RUN" -e FROM="$FROM" -e INTO="$INTO" -e NAME="$NAME" web bin/rails campaigns:merge 2>&1 | grep -v " INFO "
REMOTE
