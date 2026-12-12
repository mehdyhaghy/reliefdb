#!/bin/sh
# Read-only check for things left behind: open files and sockets per process, deleted files still
# held open, connections by state (app, database, cache), threads, memory per Puma process, cache
# keys that never expire, and the largest cache keys. Every step has a time limit. Addresses are
# not printed. Run it again later and compare: a leak is a number that keeps growing.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_leaks.sh
set -u

main() {
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
step() { echo "\n== $1"; }
limit() { timeout "$@" || echo "(step stopped or failed: exit $?)"; }
web_pid=$(docker inspect -f '{{.State.Pid}}' "$(timeout 20 $dc ps -q web)" 2>/dev/null || echo "")

echo "== $(date -u +%Y-%m-%dT%H:%M:%SZ), web container up since $(docker inspect -f '{{.State.StartedAt}}' "$(timeout 20 $dc ps -q web)" 2>/dev/null)"

step "Puma processes: memory, open files by kind, threads, age"
limit 30 $dc exec -T web sh -c '
for p in $(ls /proc | grep -E "^[0-9]+$"); do
  [ -r /proc/$p/cmdline ] || continue
  cmd=$(tr "\0" " " < /proc/$p/cmdline | cut -c1-50)
  [ -n "$cmd" ] || continue
  rss=$(awk "/^VmRSS/ { print \$2 }" /proc/$p/status)
  swap=$(awk "/^VmSwap/ { print \$2 }" /proc/$p/status)
  threads=$(awk "/^Threads/ { print \$2 }" /proc/$p/status)
  files=0; sockets=0; pipes=0; other=0
  for f in /proc/$p/fd/*; do
    t=$(readlink "$f" 2>/dev/null) || continue
    case "$t" in socket:*) sockets=$((sockets+1));; pipe:*) pipes=$((pipes+1));; /*) files=$((files+1));; *) other=$((other+1));; esac
  done
  echo "pid=$p rss_kb=$rss swap_kb=$swap threads=$threads files=$files sockets=$sockets pipes=$pipes other=$other cmd=$cmd"
done'

step "Regular files held open in the web container (count per path)"
limit 30 $dc exec -T web sh -c 'for f in /proc/[0-9]*/fd/*; do readlink "$f"; done 2>/dev/null | grep "^/" | grep -v "^/dev/" | sort | uniq -c | sort -rn | head -n 25'

step "Thread names in the Puma processes (scheduler threads should appear once per process that runs them)"
# The web image has no ps or pgrep: find puma processes through /proc.
limit 30 $dc exec -T web sh -c 'for p in $(grep -l "^puma" /proc/[0-9]*/cmdline 2>/dev/null | cut -d/ -f3); do echo "pid $p: $(cat /proc/$p/task/*/comm 2>/dev/null | sort | uniq -c | tr -s " " | tr "\n" ";")"; done'

step "Deleted files still held open on the host (space not freed until closed)"
timeout 30 find /proc/[0-9]*/fd -lname '*(deleted)' -printf '%l\n' 2>/dev/null | sort | uniq -c | sort -rn | head -n 15 | grep . || echo "(none)"

step "TCP connections of the web container by state and remote port (5432 database, 6379 cache, 3000 from the proxy)"
if [ -n "$web_pid" ]; then
  timeout 20 nsenter -t "$web_pid" -n ss -Htan 2>/dev/null |
    awk '{ split($4, l, ":"); split($5, r, ":"); port = (l[length(l)] == "3000") ? "in:3000" : "out:" r[length(r)]; print $1, port }' | sort | uniq -c | sort -rn
fi
step "Host sockets summary"
ss -s | head -n 8

step "Pingap open files and connections"
pingap_pid=$(docker inspect -f '{{.State.Pid}}' "$(timeout 20 $dc ps -q pingap)" 2>/dev/null || echo "")
if [ -n "$pingap_pid" ]; then
  echo "open files: $(ls /proc/$pingap_pid/fd | wc -l), limit $(awk '/Max open files/ { print $4 }' /proc/$pingap_pid/limits)"
  timeout 20 nsenter -t "$pingap_pid" -n ss -Htan 2>/dev/null | awk '{ print $1 }' | sort | uniq -c | sort -rn
fi

step "Database connections: by application, state and age (seconds)"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "
  select coalesce(nullif(application_name, ''), backend_type), coalesce(state, '-'), count(*),
         coalesce(max(extract(epoch from now() - backend_start))::int, 0) as oldest_connection,
         coalesce(max(extract(epoch from now() - state_change))::int, 0) as longest_in_state
  from pg_stat_activity group by 1, 2 order by 3 desc"
echo "idle in transaction (should be none):"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "select pid, extract(epoch from now() - state_change)::int, left(query, 80) from pg_stat_activity where state like 'idle in transaction%'"
echo "max_connections: $(timeout 20 $dc exec -T db psql -U relief_user -d relief_production -Atc 'show max_connections')"
echo "locks waiting: $(timeout 20 $dc exec -T db psql -U relief_user -d relief_production -Atc 'select count(*) from pg_locks where not granted')"

valkey() { timeout 60 $dc exec -T valkey sh -c 'VALKEYCLI_AUTH="$VALKEY_PASSWORD" valkey-cli --no-auth-warning "$@"' valkey "$@"; }
step "Valkey: memory, clients, keys (keys=all, expires=keys with a time limit)"
valkey info memory | grep -E "^(used_memory_human|used_memory_peak_human|maxmemory_human|maxmemory_policy|mem_fragmentation_ratio):"
valkey info clients | grep -E "^(connected_clients|blocked_clients):"
valkey info keyspace | grep -E "^db"
echo "client connections by name and idle seconds (newest 15 of the longest idle):"
valkey client list | awk '{ for (i = 1; i <= NF; i++) { split($i, kv, "="); v[kv[1]] = kv[2] } print "idle=" v["idle"], "name=" v["name"], "cmd=" v["cmd"] }' | sort -t= -k2 -n -r | head -n 15

step "Valkey keys with no time limit, by prefix (first 20000 keys scanned)"
valkey --scan --count 1000 | head -n 20000 > /tmp/reliefdb-keys.$$ || true
echo "scanned: $(wc -l < /tmp/reliefdb-keys.$$)"
awk '{ printf "TTL \"%s\"\n", $0 }' /tmp/reliefdb-keys.$$ | timeout 60 $dc exec -T valkey sh -c 'VALKEYCLI_AUTH="$VALKEY_PASSWORD" valkey-cli --no-auth-warning' > /tmp/reliefdb-ttls.$$ || true
paste -d' ' /tmp/reliefdb-ttls.$$ /tmp/reliefdb-keys.$$ | awk '$1 == -1 { sub(/^-1 /, ""); key = $0; sub(/[:\/].*/, "", key); print key }' | sort | uniq -c | sort -rn | head -n 15 | grep . || echo "(none)"
echo "all scanned keys by prefix:"
sed -E 's/[:\/].*//' /tmp/reliefdb-keys.$$ | sort | uniq -c | sort -rn | head -n 15
rm -f /tmp/reliefdb-keys.$$ /tmp/reliefdb-ttls.$$

step "Valkey largest keys (sampled gently)"
valkey --memkeys -i 0.01 2>/dev/null | grep -E "Biggest|found|keys with|bytes" | sed -E 's/"([^"]{40})[^"]*"/"\1..."/' | head -n 12

step "Session cookie risk: most needs and surpluses on one facility (quick edit keeps their ids in the 4 KB session cookie)"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "
  select shelter_id, count(*) from conditions where type in ('Need', 'Surplus') group by 1 order by 2 desc limit 3"

step "Temporary files in the web container"
limit 20 $dc exec -T web sh -c 'du -sh /tmp /rails/tmp 2>/dev/null; find /tmp /rails/tmp -type f -mmin +1440 2>/dev/null | wc -l | sed "s/^/files older than a day: /"'

echo "\n== Done $(date -u +%H:%M:%SZ)"
}

main < /dev/null
