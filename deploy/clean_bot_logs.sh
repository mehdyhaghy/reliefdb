#!/bin/sh
# Removes crawler traffic: deletes the access logs of past days, keeps only browser lines in today's,
# and empties the visitor stats, to be counted again from what is left (bin/rails stats:rebuild,
# run after this). Later days are compressed with zstd by Pingap (log_compress_* in production.toml).
#
# In today's file a line is kept only when its address fetched a page's assets (/assets/...) that
# day: browsers do, the crawlers that walk the filter links from one address per request do not.
# Pingap is appending to it, so it is rewritten in place; lines written meanwhile are lost.
#
# Run on the server as root: sh /opt/reliefdb/deploy/clean_bot_logs.sh
set -eu

cd /opt/reliefdb
logs=$(docker volume inspect deploy_pingap_logs --format '{{.Mountpoint}}')
today="$logs/access.log.$(date -u +%F)"

echo "== before"; df -h / | tail -1; du -sh "$logs"

for path in "$logs"/access.log.*; do
  [ "$path" = "$today" ] || rm -f "$path"
done

if [ -f "$today" ]; then
  nice -n 19 ionice -c3 mawk '
    function ip(line) { return match(line, /"ip":"[^"]*"/) ? substr(line, RSTART + 6, RLENGTH - 7) : "" }
    FNR == NR { if (index($0, "\"uri\":\"/assets/")) browser[ip($0)] = 1; next }
    ip($0) in browser
  ' "$today" "$today" > "$today.tmp"
  cat "$today.tmp" > "$today"
  rm -f "$today.tmp"
fi

echo "== emptying the visitor stats"
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml exec -T db \
  psql -U relief_user -d relief_production -c "TRUNCATE stat_pageviews, stat_visits, stat_log_cursors"

echo "== after"; df -h / | tail -1; du -sh "$logs"; ls -la "$logs"
