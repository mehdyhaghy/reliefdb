#!/bin/sh
# Read-only report for Admin › Visitor stats: table sizes, visits and page views per day, how long
# each part of the page takes for a few date ranges, the plan of its main query, and which TLS
# clients today's counted visitors came from (a browser always sends ALPN: h2 or h1 in its JA4).
# Every query has a 60 s statement timeout and every step a time limit.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_stats.sh
set -u

main() {
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
psql() { timeout 90 $dc exec -T db psql -U relief_user -d relief_production -v ON_ERROR_STOP=0 -Atc "set statement_timeout = '60s'; $1"; }

echo "== Table sizes (rows estimated, total size with indexes)"
psql "select relname, reltuples::bigint, pg_size_pretty(pg_total_relation_size(oid)) from pg_class where relname in ('stat_visits', 'stat_pageviews', 'stat_staff_keys', 'stat_log_cursors') order by 1"

echo "\n== Visits, visitors and page views per day (Eastern), last 14 days"
psql "select (started_at at time zone 'UTC' at time zone 'America/New_York')::date as day, count(*) as visits, count(distinct visitor_key) as visitors, sum(pageviews) as views,
             round(100.0 * count(*) filter (where pageviews = 1) / greatest(count(*), 1)) as bounce_pct, count(*) filter (where staff) as staff_visits
      from stat_visits where started_at > now() - interval '14 days' group by 1 order by 1"

echo "\n== Top browsers and countries today"
psql "select browser, os, count(*) from stat_visits where started_at > date_trunc('day', now() at time zone 'America/New_York') at time zone 'America/New_York' group by 1, 2 order by 3 desc limit 8"
psql "select coalesce(country, '?'), count(*) from stat_visits where started_at > date_trunc('day', now() at time zone 'America/New_York') at time zone 'America/New_York' group by 1 order by 2 desc limit 8"

echo "\n== Plan of the totals query over 28 days"
psql "explain (analyze, buffers, timing off) select count(distinct visitor_key), count(*), coalesce(sum(pageviews), 0) from stat_visits where staff = false and started_at >= now() - interval '28 days'" | head -n 20

echo "\n== Time of each part of the page, in ms (60 s limit per query)"
timeout 400 $dc exec -T web nice -n 10 bin/rails runner - <<'RUBY'
StatVisit.connection.execute("set statement_timeout = '60s'")
%w[today 7d 28d].each do |range|
  report = VisitorStatsReport.new({ range: range })
  times = {}
  %i[totals previous_totals series top_pages entry_pages referrers countries languages devices browsers operating_systems active_now last_page_view_at].each do |part|
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    begin
      report.public_send(part)
      times[part] = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    rescue ActiveRecord::QueryCanceled
      times[part] = "timeout"
    end
  end
  total = times.values.grep(Integer).sum
  puts "#{range}: total=#{total}ms #{times.map { |k, v| "#{k}=#{v}" }.join(" ")}"
end
RUBY

ingest_check=$(cat <<'RUBY'
require "json"
ingest = VisitorLogIngest.new
file = Dir.glob(File.join(VisitorLogIngest::LOG_DIR, VisitorLogIngest::FILE_PATTERN)).reject { |f| f.end_with?(".zst") }.max
abort "no log" unless file
alpn = Hash.new(0)
by_ja4 = Hash.new { |h, k| h[k] = [ 0, Hash.new(0) ] }
lines = counted = 0
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 150
File.foreach(file, encoding: Encoding::UTF_8) do |line|
  lines += 1
  break if (lines % 5000).zero? && Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  e = JSON.parse(line) rescue next
  next unless e.is_a?(Hash) && ingest.send(:page_load?, e)
  agent = e["user_agent"].to_s
  next if !agent.start_with?("Mozilla/") || Browser.new(agent).bot? || ingest.send(:page_path, e["uri"]).nil?
  counted += 1
  ja4 = e["ja4"].to_s
  alpn[ja4.empty? ? "(no ja4)" : ja4[8, 2]] += 1
  entry = by_ja4[ja4]
  entry[0] += 1
  entry[1][agent[/(Firefox|Edg|OPR|Chrome|Safari)\/\d+/].to_s] += 1 if entry[1].size < 50
end
puts "#{File.basename(file)}: #{lines} lines read, #{counted} counted as page views by people"
puts "by ALPN in the JA4 (h2/h1 = browser-like, 00 = none): #{alpn.sort_by { |_, n| -n }.to_h}"
by_ja4.sort_by { |_, v| -v[0] }.first(8).each { |ja4, (n, agents)| puts "#{ja4} counted=#{n} claims=#{agents.sort_by { |_, c| -c }.first(4).to_h}" }
RUBY
)
echo "\n== Today's counted page views by TLS client"
timeout 200 $dc exec -T web nice -n 10 bin/rails runner "$ingest_check"
echo "\n== Done $(date -u +%H:%M:%SZ)"
}

main < /dev/null
