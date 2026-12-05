#!/bin/sh
# Moves production to the PostgreSQL major version named in deploy/docker-compose.prod.yml
# by dump and restore into that version's new volume. The old volume is left untouched for rollback.
# Run on the server after the new code is copied and before deploy/vps.sh (which refuses to deploy
# while the running database is on another major version):
#   cd /opt/reliefdb && sh deploy/upgrade_postgres.sh && sh deploy/vps.sh
# The site is down for the dump and restore (a few minutes).
set -eu
cd "$(dirname "$0")/.."
C="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
want=$(sed -n 's/^ *image: postgres:\([0-9]*\).*/\1/p' deploy/docker-compose.prod.yml | head -1)
old=$($C ps -q db)
[ -n "$old" ] || { echo "The db container is not running." >&2; exit 1; }
have=$(docker exec "$old" sh -c 'echo $PG_MAJOR')
if [ "$have" = "$want" ]; then
  echo "Already on PostgreSQL $want."
  exit 0
fi

# Exact row counts of every table, to compare the restore with the original.
COUNTS="select table_name || ' ' || (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from public.%I', table_name), false, true, '')))[1]::text from information_schema.tables where table_schema = 'public' and table_type = 'BASE TABLE' order by 1"
stamp=$(date -u +%Y%m%dT%H%M%SZ)
dump=deploy/backup/pre-postgres$want-$stamp.dump
before=deploy/backup/pre-postgres$want-$stamp-counts.txt
after=deploy/backup/post-postgres$want-$stamp-counts.txt
rollback() {
  echo "Production is stopped. The PostgreSQL $have data is untouched in its old volume. To go back:" >&2
  echo "  sed -i 's/postgres:$want\\.[0-9]*/postgres:<old $have.x tag>/; s/postgres${want}_data/postgres${have}_data/g' deploy/docker-compose.prod.yml" >&2
  echo "  $C up -d --wait" >&2
}

echo "Stopping the site, then dumping PostgreSQL $have..."
$C stop pingap web web_standby backups
docker exec "$old" pg_dump -U relief_user -Fc relief_production > "$dump"
docker exec "$old" psql -U relief_user -d relief_production -Atc "$COUNTS" > "$before"
ls -la "$dump"
echo "$(wc -l < "$before" | tr -d " ") tables."

echo "Starting PostgreSQL $want on its new volume..."
$C up -d --no-deps --wait db
new=$($C ps -q db)
if [ "$(docker exec "$new" sh -c 'echo $PG_MAJOR')" != "$want" ]; then
  echo "The new db container is not PostgreSQL $want." >&2
  rollback
  exit 1
fi
tables=$(docker exec "$new" psql -U relief_user -d relief_production -Atc "select count(*) from information_schema.tables where table_schema = 'public'")
if [ "$tables" != 0 ]; then
  echo "The PostgreSQL $want database already has $tables tables; not restoring over it." >&2
  rollback
  exit 1
fi

echo "Restoring..."
if ! docker exec -i "$new" pg_restore -U relief_user -d relief_production --no-owner --no-acl --exit-on-error < "$dump"; then
  echo "Restore failed." >&2
  rollback
  exit 1
fi
docker exec "$new" vacuumdb -U relief_user -d relief_production --analyze-only --quiet
docker exec "$new" psql -U relief_user -d relief_production -Atc "$COUNTS" > "$after"
if ! diff "$before" "$after"; then
  echo "Row counts differ after the restore." >&2
  rollback
  exit 1
fi
echo "Row counts match on all $(wc -l < "$after" | tr -d " ") tables."

# The backup worker is left for deploy/vps.sh: its image must be rebuilt on the new pg_dump.
echo "Starting the site on the current app image..."
$C up -d --wait pingap web
docker exec "$new" psql -U relief_user -d relief_production -Atc "select version()"
echo "Done. Now run: sh deploy/vps.sh"
