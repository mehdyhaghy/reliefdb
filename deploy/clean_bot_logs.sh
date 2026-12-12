#!/bin/sh
# Removes crawler traffic from the Pingap access logs and empties the visitor stats, to be counted
# again from what is left (bin/rails stats:rebuild, run after this).
#
# A line is kept only when its address fetched a page's assets (/assets/...) in the same day's
# file: browsers do, the crawlers that walk the filter links from one address per request do not.
# Rolled days are replaced by their filtered copy; today's file, which Pingap is appending to, is
# rewritten in place (lines written while it is filtered are lost). Compressed days are left alone.
#
# Run on the server as root: sh /opt/reliefdb/deploy/clean_bot_logs.sh
set -eu

cd /opt/reliefdb
logs=$(docker volume inspect deploy_pingap_logs --format '{{.Mountpoint}}')
today="access.log.$(date -u +%F)"

echo "== before"; df -h / | tail -1; du -sh "$logs"

for path in "$logs"/access.log.*; do
  case "$path" in *.zst|*.tmp) continue ;; esac
  name=$(basename "$path")
  tmp="$path.tmp"
  nice -n 19 ionice -c3 mawk '
    function ip(line) { return match(line, /"ip":"[^"]*"/) ? substr(line, RSTART + 6, RLENGTH - 7) : "" }
    FNR == NR { if (index($0, "\"uri\":\"/assets/")) browser[ip($0)] = 1; next }
    ip($0) in browser
  ' "$path" "$path" > "$tmp"
  before=$(du -h "$path" | cut -f1)
  if [ "$name" = "$today" ]; then
    cat "$tmp" > "$path" && rm -f "$tmp"
  else
    touch -r "$path" "$tmp" && mv "$tmp" "$path"
  fi
  echo "$name: $before -> $(du -h "$path" | cut -f1)"
done

echo "== emptying the visitor stats"
docker compose --env-file .env.production -f deploy/docker-compose.prod.yml exec -T db \
  psql -U relief_user -d relief_production -c "TRUNCATE stat_pageviews, stat_visits, stat_log_cursors"

echo "== after"; df -h / | tail -1; du -sh "$logs"
