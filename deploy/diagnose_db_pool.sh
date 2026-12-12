#!/bin/sh
# Read-only check of database connection pooling: Postgres limits and timeouts, every app
# connection with its age and state in three samples a minute apart (the same backend pid in
# every sample means the connection is reused; new pids mean churn), which web process holds each
# one, and how many sessions Postgres opened and abandoned in that minute.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_db_pool.sh
set -u

main() {
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
psql() { timeout 30 $dc exec -T db psql -U relief_user -d relief_production -v ON_ERROR_STOP=0 -Atc "set statement_timeout = '10s'; $1"; }

echo "== $(date -u +%Y-%m-%dT%H:%M:%SZ) deployed $(git rev-parse --short HEAD 2>/dev/null)"
echo "\n== Postgres limits and timeouts"
psql "select name, setting, unit from pg_settings where name in ('max_connections', 'superuser_reserved_connections', 'idle_session_timeout', 'idle_in_transaction_session_timeout', 'tcp_keepalives_idle', 'statement_timeout') order by 1"

echo "\n== App settings in the web container (pool = RAILS_MAX_THREADS per process)"
# The web image has no ps: list puma processes through /proc.
timeout 20 $dc exec -T web sh -c 'echo "RAILS_MAX_THREADS=${RAILS_MAX_THREADS:-unset} WEB_CONCURRENCY=${WEB_CONCURRENCY:-unset}"; for d in /proc/[0-9]*; do a=$(tr "\0" " " < $d/cmdline 2>/dev/null); case $a in puma*) echo "pid ${d#/proc/} ppid $(cut -d" " -f4 $d/stat) threads $(ls $d/task | wc -l) rss $(awk "/^VmRSS/ { print \$2 }" $d/status)kB: $a";; esac; done'

sessions() { psql "select sessions, sessions_abandoned, sessions_fatal, sessions_killed, numbackends, xact_commit, xact_rollback from pg_stat_database where datname = 'relief_production'"; }
echo "\n== Sessions opened so far (sessions|abandoned|fatal|killed|now open|commits|rollbacks)"
before=$(sessions); echo "$before"

for n in 1 2 3; do
  echo "\n== Sample $n at $(date -u +%H:%M:%SZ): pid|client port|connected for|state|in state for|transaction age|wait|query"
  psql "select pid, client_port, date_trunc('second', now() - backend_start), state, date_trunc('second', now() - state_change), coalesce(date_trunc('second', now() - xact_start)::text, '-'), coalesce(wait_event, '-'), left(regexp_replace(query, '\s+', ' ', 'g'), 70)
        from pg_stat_activity where datname = 'relief_production' and usename = 'relief_user' and pid <> pg_backend_pid() order by backend_start" > /tmp/dbpool.$n
  cat /tmp/dbpool.$n
  echo "-- by state:"; cut -d'|' -f4 /tmp/dbpool.$n | sort | uniq -c
  [ "$n" -lt 3 ] && sleep 60
done

echo "\n== Reuse: pids in sample 1 still open in sample 3, and new ones"
cut -d'|' -f1 /tmp/dbpool.1 | sort > /tmp/dbpool.a; cut -d'|' -f1 /tmp/dbpool.3 | sort > /tmp/dbpool.b
echo "kept: $(comm -12 /tmp/dbpool.a /tmp/dbpool.b | wc -l)  closed: $(comm -23 /tmp/dbpool.a /tmp/dbpool.b | wc -l)  new: $(comm -13 /tmp/dbpool.a /tmp/dbpool.b | wc -l)"

echo "\n== Sessions after two minutes (compare with above: a jump in sessions means connections are opened per request)"
sessions

echo "\n== Which web process holds each database connection (by process id; see the ps list above)"
web_pid=$(docker inspect -f '{{.State.Pid}}' "$(timeout 20 $dc ps -q web)" 2>/dev/null || echo "")
if [ -n "$web_pid" ]; then
  timeout 20 nsenter -t "$web_pid" -n ss -Htnp 'dport = :5432' 2>/dev/null |
    sed -E 's/.*pid=([0-9]+).*/\1/' | sort | uniq -c |
    while read -r count pid; do echo "$count connections: $(ps -o args= -p "$pid" 2>/dev/null | cut -c1-80) (host pid $pid)"; done
fi

echo "\n== Long transactions or waits right now (empty is good)"
psql "select pid, state, date_trunc('second', now() - xact_start), wait_event_type, wait_event, left(query, 80) from pg_stat_activity where datname = 'relief_production' and (state like 'idle in transaction%' or now() - xact_start > interval '30 seconds' or wait_event_type = 'Lock')"
rm -f /tmp/dbpool.*
echo "\n== Done $(date -u +%H:%M:%SZ)"
}

main < /dev/null
