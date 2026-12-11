#!/bin/sh
# Read-only report for "the site feels slow": host load and memory, container health, response
# times from the proxy's access log by hour and by page, and the slowest requests in the app log.
# Addresses show as short hashes only. HOURS (default 48) sets how far back it looks.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_slowness.sh
set -eu
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
HOURS=${HOURS:-48}

echo "== Host $(date -u +%Y-%m-%dT%H:%M:%SZ)"
uptime
echo "cores: $(nproc)"
free -m
df -h / | tail -n 1
echo "\n== CPU and swap activity, 5 seconds (us sy id wa st = user, system, idle, waiting on disk, stolen)"
vmstat 1 5 | tail -n 6

echo "\n== Deployed revision"
git -C /opt/reliefdb-src.git log -1 --format='%h %cI %s' main 2>/dev/null | cut -c1-140 || echo "(unknown)"

echo "\n== Containers"
$dc ps --format '{{.Service}} {{.Image}} {{.Status}}'
for id in $($dc ps -q); do
  docker inspect --format '{{.Name}} restarts={{.RestartCount}} oom_killed={{.State.OOMKilled}} started={{.State.StartedAt}}' "$id"
done
docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}'

echo "\n== Out of memory kills in the kernel log (last ${HOURS}h)"
journalctl -k --since "-${HOURS}h" --no-pager 2>/dev/null | grep -iE "out of memory|oom-kill" | tail -n 10 || true

echo "\n== Database connections by state, and size"
$dc exec -T db psql -U relief_user -d relief_production -Atc "select coalesce(state, 'background'), count(*), coalesce(max(extract(epoch from now() - query_start))::int, 0) as oldest_seconds from pg_stat_activity group by 1 order by 2 desc" || true
$dc exec -T db psql -U relief_user -d relief_production -Atc "select pg_size_pretty(pg_database_size(current_database()))" || true

echo "\n== Proxy warnings and errors (last ${HOURS}h): count, then the newest 15"
$dc logs --since "${HOURS}h" --no-log-prefix pingap 2>&1 | grep -E " (WARN|ERROR) " > /tmp/reliefdb-pingap-problems.$$ || true
wc -l < /tmp/reliefdb-pingap-problems.$$
tail -n 15 /tmp/reliefdb-pingap-problems.$$ | cut -c1-260 | sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/x.x.x.x/g'
rm -f /tmp/reliefdb-pingap-problems.$$

access_report=$(cat <<'RUBY'
require "json"
require "time"
require "digest"
hours = ENV.fetch("HOURS", "48").to_i
since = Time.now.utc - hours * 3600
files = Dir.glob("/pingap-logs/access.log*").select { |f| File.file?(f) && File.mtime(f) >= since - 86_400 }.sort
rows = []
files.each do |file|
  File.foreach(file, encoding: Encoding::UTF_8) do |line|
    e = JSON.parse(line) rescue next
    next unless e.is_a?(Hash)
    t = Time.iso8601(e["time"].to_s) rescue next
    next if t < since
    path = e["uri"].to_s.split("?").first.to_s
    rows << [ t, e["latency"].to_s.to_f, e["status"].to_i, path, e["method"].to_s, e["ip"].to_s, e["user_agent"].to_s, e["type"].to_s, e["size"].to_i ]
  end
end
puts "files read: #{files.map { |f| File.basename(f) }.join(", ")}; requests since #{since.iso8601}: #{rows.size}"
exit if rows.empty?
unit = rows.map { |r| r[1] }.max > 100_000 ? "(latency unit looks odd, check)" : ""
pct = ->(values, q) { s = values.sort; s[((s.size - 1) * q).round] }
line = lambda do |label, set|
  lat = set.map { |r| r[1] }
  format("%-34s n=%-6d p50=%-6d p95=%-6d p99=%-6d max=%-7d over2s=%-4d 429=%-4d 5xx=%d", label, set.size, pct.(lat, 0.5), pct.(lat, 0.95), pct.(lat, 0.99), lat.max,
         lat.count { |v| v > 2000 }, set.count { |r| r[2] == 429 }, set.count { |r| r[2] >= 500 })
end
pages = rows.reject { |r| r[3].start_with?("/assets/") || r[3] == "/up" }

puts "\n-- Response time in ms by hour (UTC), everything but /assets #{unit}"
pages.group_by { |r| r[0].strftime("%m-%d %H:00") }.sort.each { |hour, set| puts line.(hour, set) }

puts "\n-- By page (numbers in the path folded to :id), 15 with the most time spent"
group = ->(path) { path.gsub(%r{/\d+(?=/|$)}, "/:id").sub(%r{\A/(es|fr|pt-br)(?=/|\z)}, "/:lang")[0, 34] }
pages.group_by { |r| group.(r[3]) }.sort_by { |_, set| -set.sum { |r| r[1] } }.first(15).each { |path, set| puts line.(path, set) }

puts "\n-- Assets"
assets = rows.select { |r| r[3].start_with?("/assets/") }
puts line.("/assets/*", assets) unless assets.empty?
puts "asset responses by status: #{assets.group_by { |r| r[2] }.transform_values(&:size).sort.to_h}"

puts "\n-- 25 slowest requests"
pages.max_by(25) { |r| r[1] }.each do |r|
  puts [ r[0].strftime("%m-%d %H:%M:%S"), r[4], r[3][0, 60], r[2], "#{r[1].round}ms", "#{r[8]}B", "who=#{Digest::SHA256.hexdigest(r[5])[0, 6]}", r[6][0, 40] ].join(" | ")
end

puts "\n-- Busiest addresses (hashed), 12"
rows.group_by { |r| r[5] }.sort_by { |_, set| -set.size }.first(12).each do |ip, set|
  agents = set.map { |r| r[6][0, 50] }.tally.max_by { |_, n| n }.first
  puts "who=#{Digest::SHA256.hexdigest(ip)[0, 6]} requests=#{set.size} 429=#{set.count { |r| r[2] == 429 }} top page=#{set.map { |r| group.(r[3]) }.tally.max_by { |_, n| n }.first} agent=#{agents}"
end

puts "\n-- Status codes"
puts rows.group_by { |r| r[2] }.transform_values(&:size).sort.to_h
RUBY
)
echo "\n== Proxy access log (last ${HOURS}h)"
$dc exec -T -e HOURS="$HOURS" web ruby -e "$access_report"

app_report=$(cat <<'RUBY'
requests = {}
done = []
errors = Hash.new(0)
STDIN.each_line do |raw|
  line = raw.scrub
  errors[line[/\b([A-Z]\w+(?:::\w+)*(?:Error|Timeout|Exception))\b/, 1]] += 1 if line.include?(" ERROR ") || line.include?(" FATAL ")
  id = line[/\[([0-9a-f-]{36})\]/, 1] or next
  if (m = line.match(/Started (\w+) "([^"?]*)/))
    requests[id] = { at: line[0, 19], verb: m[1], path: m[2] }
  elsif (m = line.match(/Processing by (\S+) as (\S+)/))
    (requests[id] ||= {})[:action] = "#{m[1]} #{m[2]}"
  elsif (m = line.match(/Completed (\d+) .*? in (\d+)ms/))
    r = requests.delete(id) || {}
    done << r.merge(status: m[1].to_i, ms: m[2].to_i, db: line[/ActiveRecord: ([\d.]+)ms/, 1].to_f, queries: line[/\((\d+) quer/, 1].to_i,
                    views: line[/Views: ([\d.]+)ms/, 1].to_f, gc: line[/GC: ([\d.]+)ms/, 1].to_f)
  end
end
puts "completed requests in the app log: #{done.size}, from #{done.first&.dig(:at)} to #{done.last&.dig(:at)} UTC"
exit if done.empty?
pct = ->(values, q) { s = values.sort; s[((s.size - 1) * q).round] }
puts "\n-- By action, 15 with the most time spent (ms; db and gc are averages)"
done.group_by { |r| r[:action].to_s }.sort_by { |_, set| -set.sum { |r| r[:ms] } }.first(15).each do |action, set|
  ms = set.map { |r| r[:ms] }
  puts format("%-46s n=%-6d p50=%-5d p95=%-6d max=%-6d db=%-6.0f queries=%-4.0f gc=%.0f", action[0, 46], set.size, pct.(ms, 0.5), pct.(ms, 0.95), ms.max,
              set.sum { |r| r[:db] } / set.size, set.sum { |r| r[:queries] }.to_f / set.size, set.sum { |r| r[:gc] } / set.size)
end
puts "\n-- 20 slowest requests in the app"
done.max_by(20) { |r| r[:ms] }.each do |r|
  puts [ r[:at], r[:verb], r[:path].to_s[0, 60], r[:action], r[:status], "#{r[:ms]}ms", "db=#{r[:db].round}ms", "queries=#{r[:queries]}", "views=#{r[:views].round}ms", "gc=#{r[:gc].round}ms" ].join(" | ")
end
puts "\n-- Error lines by kind"
puts errors.empty? ? "(none)" : errors.sort_by { |_, n| -n }.first(12).map { |kind, n| "#{kind || "other"}: #{n}" }
RUBY
)
echo "\n== App log (last ${HOURS}h, as far back as the kept log goes)"
$dc logs --since "${HOURS}h" --no-log-prefix web 2>&1 | $dc exec -T web ruby -e "$app_report"
