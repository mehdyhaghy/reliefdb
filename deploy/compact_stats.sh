#!/bin/sh
# Gives back the space the visitor stats tables still hold from deleted rows: on 2026-12-15
# stat_visits had 160,000 visits in 677 MB after 2.1 million crawler visits were deleted, and every
# report query read all of it. VACUUM FULL rewrites each table and its indexes; while it runs (seconds
# at this size) the 5-minute log import and Admin › Visitor stats wait for it. Changes no rows.
# Run on the server as root: sh /opt/reliefdb/deploy/compact_stats.sh
set -eu
cd /opt/reliefdb
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
# Each -c runs on its own: VACUUM can not run in the transaction psql makes of one -c with several statements.
sql() { $dc exec -T db psql -U relief_user -d relief_production -v ON_ERROR_STOP=1 -At -c "set lock_timeout = '30s'" -c "$1"; }
size="select relname, pg_size_pretty(pg_total_relation_size(oid)) from pg_class where relname in ('stat_visits', 'stat_pageviews') order by 1"

echo "== before"; sql "$size"
for table in stat_pageviews stat_visits; do
  echo "== compacting $table"
  sql "vacuum (full, analyze) $table"
done
echo "== after"; sql "$size"
