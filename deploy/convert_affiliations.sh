#!/bin/sh
# Turns the legacy "Affiliation:" items into network campaigns on reliefdb.org, after a database
# snapshot (restore with pg_restore if needed). Preview first with DRY_RUN=1.
# From a dev machine: sh deploy/convert_affiliations.sh
set -eu
. "$(dirname "$0")/host.sh"
ssh -i "$SSH_KEY" "$HOST" "DRY_RUN=${DRY_RUN:-}" 'sh -s' <<'REMOTE'
set -eu
cd /opt/reliefdb
C="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
if [ "$DRY_RUN" != "1" ]; then
  f=deploy/backup/pre-change-affiliations-$(date -u +%Y%m%dT%H%M%SZ).dump
  $C exec -T db pg_dump -U relief_user -Fc relief_production > "$f"
  echo "Snapshot: $f ($(du -h "$f" | cut -f1))"
fi
$C exec -T -e DRY_RUN="$DRY_RUN" web bin/rails campaigns:convert_affiliations 2>&1 | grep -v " INFO "
REMOTE
