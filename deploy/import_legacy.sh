#!/bin/sh
# One-time import of a legacy pg_dump (custom format) into the production stack.
# Usage: sh deploy/import_legacy.sh deploy/backup/<legacy.dump>
# Stops Pingap during the import and starts it again afterwards.
set -eu
cd "$(dirname "$0")/.."
dump=${1:?Usage: sh deploy/import_legacy.sh deploy/backup/<legacy.dump>}
case "$dump" in
  deploy/backup/*) ;;
  *) echo "Place the dump under deploy/backup/ (mounted into the db container)." >&2; exit 1 ;;
esac
[ -s "$dump" ] || { echo "Missing $dump" >&2; exit 1; }
compose="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
data=deploy/backup/legacy-data.sql
trap 'rm -f "$data"' EXIT
$compose stop pingap
$compose exec -T db pg_restore --data-only --no-owner -f - "/backup/${dump#deploy/backup/}" > "$data" 2>/dev/null
$compose exec -T -e CONFIRM_LEGACY_IMPORT=1 web bin/rails runner script/import_legacy_production.rb /dev/stdin < "$data"
$compose exec -T web bin/rails passwords:migration_status
$compose up -d --wait pingap
