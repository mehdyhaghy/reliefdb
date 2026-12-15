#!/bin/sh
# Read-only profile of Admin › Visitor stats on the live data: database settings, table and index
# health, time of every query the page runs for each date range, and the plan of each slow one.
# Every query has a 20 s statement timeout; a range stops after two timeouts; the whole run has a
# time limit. Results are not cached, so this measures a first visit to the page.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/profile_stats.sh
set -u

main() {
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
psql() { timeout 60 $dc exec -T db psql -U relief_user -d relief_production -v ON_ERROR_STOP=0 -Atc "set statement_timeout = '20s'; $1"; }

echo "== Deployed revision: $(git rev-parse --short HEAD 2>/dev/null) at $(date -u +%H:%M:%SZ)"
echo "\n== Database settings"
psql "select name, setting, unit from pg_settings where name in ('shared_buffers', 'work_mem', 'effective_cache_size', 'random_page_cost', 'jit', 'max_parallel_workers_per_gather', 'maintenance_work_mem') order by 1"
timeout 20 docker stats --no-stream --format '{{.Name}} cpu={{.CPUPerc}} mem={{.MemUsage}}' 2>/dev/null | grep -E 'db|web' || true

echo "\n== Stats tables: rows, size, dead rows, last vacuum and analyze"
psql "select relname, n_live_tup, n_dead_tup, pg_size_pretty(pg_total_relation_size(relid)), coalesce(greatest(last_vacuum, last_autovacuum)::text, '-'), coalesce(greatest(last_analyze, last_autoanalyze)::text, '-') from pg_stat_user_tables where relname in ('stat_visits', 'stat_pageviews') order by 1"
echo "\n== Indexes on them: size and times used"
psql "select relname, indexrelname, pg_size_pretty(pg_relation_size(indexrelid)), idx_scan from pg_stat_user_indexes where relname in ('stat_visits', 'stat_pageviews') order by 1, 2"
echo "\n== Oldest and newest visit, visits per month"
psql "select to_char(date_trunc('month', started_at), 'YYYY-MM'), count(*) from stat_visits group by 1 order by 1"

echo "\n== Slowest statements overall (if pg_stat_statements is installed)"
psql "select round(total_exec_time)::bigint as total_ms, calls, round(mean_exec_time)::bigint as mean_ms, left(regexp_replace(query, '\s+', ' ', 'g'), 160) from pg_stat_statements order by total_exec_time desc limit 12" 2>&1 | head -n 14

echo "\n== Time of each query on the page, by range (ms; 20 s limit each)"
timeout 1200 $dc exec -T web nice -n 10 bin/rails runner - <<'RUBY'
conn = StatVisit.connection
conn.execute("set statement_timeout = '20s'")
Rails.cache = ActiveSupport::Cache::NullStore.new
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
parts = %i[totals previous_totals series top_pages entry_pages referrers countries languages devices browsers operating_systems active_now]
grouped = %i[entry_pages referrers countries languages devices browsers operating_systems]
%w[today 7d 28d 90d 12m].each do |range|
  report = VisitorStatsReport.new({ range: range })
  times = {}
  slow = []
  timeouts = 0
  started_range = clock.call
  parts.each do |part|
    if timeouts >= 2
      times[part] = "skipped"
      next
    end
    sqls = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sqls << payload[:sql] unless payload[:name] == "SCHEMA" }
    started = clock.call
    begin
      conn.unprepared_statement { report.public_send(part) }
      times[part] = ((clock.call - started) * 1000).round
    rescue ActiveRecord::QueryCanceled
      times[part] = "timeout"
      timeouts += 1
      conn.execute("set statement_timeout = '20s'") rescue nil
    ensure
      ActiveSupport::Notifications.unsubscribe(sub)
    end
    # One plan per query shape: the grouped panels all run the same query on another column.
    next if grouped.include?(part) && slow.any? { |p, *| grouped.include?(p) }
    slow << [ part, times[part], sqls.select { |s| s.lstrip.match?(/\ASELECT/i) } ] if times[part] == "timeout" || times[part] > 1000
  end
  total = times.values.grep(Integer).sum
  puts "\n#{range} (#{report.from}..#{report.to}): total=#{total}ms wall=#{((clock.call - started_range) * 1000).round}ms"
  puts "  " + times.map { |k, v| "#{k}=#{v}" }.join(" ")
  slow.each do |part, took, sqls|
    sqls.each do |sql|
      puts "\n  -- plan for #{part} (#{took}): #{sql.gsub(/\s+/, " ")[0, 300]}"
      explain = took == "timeout" ? "EXPLAIN " : "EXPLAIN (ANALYZE, BUFFERS) "
      begin
        conn.select_rows(explain + sql).first(30).each { |(line)| puts "  #{line}" }
      rescue ActiveRecord::QueryCanceled
        puts "  (plan timed out)"
        conn.execute("set statement_timeout = '20s'") rescue nil
      end
    end
  end
end
RUBY
echo "\n== Done $(date -u +%H:%M:%SZ)"
}

main < /dev/null
