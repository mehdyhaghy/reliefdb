#!/bin/sh
# Read-only report for "the site feels slow": host load, memory and swap, container health, response
# times from the proxy's access log by hour and by page, and the slowest requests in the app log.
# Addresses show as short hashes only. HOURS (default 24) sets how far back it looks. Every step
# has a time limit and reads a capped number of log lines, so the report cannot load the server.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_slowness.sh
set -u
HOURS=${HOURS:-24}
MAX_LINES=${MAX_LINES:-300000}

main() {
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
step() { echo "\n== $1"; }
limit() { timeout "$@" || echo "(step stopped or failed: exit $?)"; }

echo "== Host $(date -u +%Y-%m-%dT%H:%M:%SZ)"
uptime
echo "cores: $(nproc)"
free -m
df -h / | tail -n 1

step "Swap: devices, and how readily the kernel uses it (swappiness)"
swapon --show 2>/dev/null | grep . || echo "(no swap device or file)"
cat /proc/sys/vm/swappiness
grep -E "^(MemTotal|MemAvailable|SwapTotal|SwapFree|Dirty|Writeback):" /proc/meminfo

step "CPU, swap in/out and disk wait, 5 seconds (si so = swap in/out; us sy id wa st = user, system, idle, disk wait, stolen)"
vmstat 1 5

step "Memory and disk pressure (share of time tasks waited, last 10 s / 60 s / 5 min)"
for kind in cpu memory io; do echo "$kind: $(head -n 1 /proc/pressure/$kind 2>/dev/null)"; done

step "Largest processes by memory"
ps -eo rss,pcpu,etimes,comm --sort=-rss | head -n 12

step "Earlier runs of this report still going (should be none)"
pgrep -af "ruby -e" | cut -c1-80 || echo "(none)"

step "Deployed revision"
git -C /opt/reliefdb-src.git log -1 --format='%h %cI %s' main 2>/dev/null | cut -c1-140

step "Containers"
limit 30 $dc ps --format '{{.Service}} {{.Image}} {{.Status}}'
for id in $(timeout 30 $dc ps -q); do
  docker inspect --format '{{.Name}} restarts={{.RestartCount}} oom_killed={{.State.OOMKilled}} started={{.State.StartedAt}}' "$id"
done
limit 30 docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}'

step "Out of memory kills in the kernel log (last ${HOURS}h)"
timeout 30 journalctl -k --since "-${HOURS}h" --no-pager 2>/dev/null | grep -iE "out of memory|oom-kill" | tail -n 10

step "Database connections by state (count, oldest query in seconds), and size"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "select coalesce(state, 'background'), count(*), coalesce(max(extract(epoch from now() - query_start))::int, 0) from pg_stat_activity group by 1 order by 2 desc"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "select pg_size_pretty(pg_database_size(current_database()))"

step "Proxy warnings and errors (last ${HOURS}h, newest $MAX_LINES lines): count, then the newest 12"
problems=$(timeout 60 $dc logs --since "${HOURS}h" --tail "$MAX_LINES" --no-log-prefix pingap 2>&1 | grep -E " (WARN|ERROR) ")
echo "$problems" | grep -c . || true
echo "$problems" | tail -n 12 | cut -c1-260 | sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/x.x.x.x/g'

access_report() {
cat <<'RUBY'
require "json"
require "time"
require "digest"
since = Time.now.utc - ENV.fetch("HOURS", "24").to_i * 3600
group = ->(path) { path.gsub(%r{/\d+(?=/|$)}, "/:id").sub(%r{\A/(es|fr|pt-br)(?=/|\z)}, "/:lang")[0, 34] }
new_set = -> { { lat: [], limited: 0, errors: 0 } }
by_hour = Hash.new { |h, k| h[k] = new_set.() }
by_page = Hash.new { |h, k| h[k] = new_set.() }
assets = new_set.()
asset_status = Hash.new(0)
statuses = Hash.new(0)
who = Hash.new { |h, k| h[k] = { n: 0, limited: 0, pages: Hash.new(0), agent: "" } }
slowest = []
total = 0
STDIN.each_line do |line|
  e = JSON.parse(line.scrub) rescue next
  next unless e.is_a?(Hash)
  t = Time.iso8601(e["time"].to_s) rescue next
  next if t < since
  total += 1
  path = e["uri"].to_s.split("?").first.to_s
  ms = e["latency"].to_s.to_f
  status = e["status"].to_i
  statuses[status] += 1
  visitor = who[Digest::SHA256.hexdigest(e["ip"].to_s)[0, 6]]
  visitor[:n] += 1
  visitor[:limited] += 1 if status == 429
  visitor[:agent] = e["user_agent"].to_s[0, 50]
  next if path == "/up"
  sets = if path.start_with?("/assets/")
    asset_status[status] += 1
    [ assets ]
  else
    visitor[:pages][group.(path)] += 1
    slowest << [ ms, t.strftime("%m-%d %H:%M:%S"), e["method"], path[0, 60], status, "#{e["size"]}B", e["user_agent"].to_s[0, 40] ]
    slowest = slowest.max_by(25, &:first) if slowest.size > 2000
    [ by_hour[t.strftime("%m-%d %H:00")], by_page[group.(path)] ]
  end
  sets.each { |set| set[:lat] << ms; set[:limited] += 1 if status == 429; set[:errors] += 1 if status >= 500 }
end
puts "requests since #{since.iso8601}: #{total}"
exit if total.zero?
pct = ->(sorted, q) { sorted[((sorted.size - 1) * q).round] }
show = lambda do |label, set|
  s = set[:lat].sort
  format("%-34s n=%-6d p50=%-6d p95=%-6d p99=%-6d max=%-7d over2s=%-4d 429=%-4d 5xx=%d", label, s.size, pct.(s, 0.5), pct.(s, 0.95), pct.(s, 0.99), s.last,
         s.count { |v| v > 2000 }, set[:limited], set[:errors])
end
puts "\n-- Response time in ms by hour (UTC), everything but /assets"
by_hour.sort.each { |hour, set| puts show.(hour, set) }
puts "\n-- By page (numbers in the path folded to :id), 15 with the most time spent"
by_page.sort_by { |_, set| -set[:lat].sum }.first(15).each { |page, set| puts show.(page, set) }
puts "\n-- Assets"
puts show.("/assets/*", assets) unless assets[:lat].empty?
puts "asset responses by status: #{asset_status.sort.to_h}"
puts "\n-- 25 slowest requests"
slowest.max_by(25, &:first).each { |r| puts [ r[1], r[2], r[3], r[4], "#{r[0].round}ms", r[5], r[6] ].join(" | ") }
puts "\n-- Busiest addresses (hashed), 12"
who.sort_by { |_, v| -v[:n] }.first(12).each do |id, v|
  puts "who=#{id} requests=#{v[:n]} 429=#{v[:limited]} top page=#{v[:pages].max_by { |_, n| n }&.first} agent=#{v[:agent]}"
end
puts "\n-- Status codes"
puts statuses.sort.to_h
RUBY
}
step "Proxy access log (last ${HOURS}h, newest $MAX_LINES requests)"
days=$(( (HOURS + 23) / 24 + 1 ))
timeout 60 $dc exec -T web sh -c "ls -1 /pingap-logs/access.log* | sort | tail -n $days | xargs cat | tail -n $MAX_LINES" |
  limit 120 $dc exec -T -e HOURS="$HOURS" web nice -n 10 timeout 100 ruby -e "$(access_report)"

app_report() {
cat <<'RUBY'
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
}
step "App log (last ${HOURS}h, newest $MAX_LINES lines)"
timeout 90 $dc logs --since "${HOURS}h" --tail "$MAX_LINES" --no-log-prefix web 2>&1 |
  limit 120 $dc exec -T web nice -n 10 timeout 100 ruby -e "$(app_report)"
echo "\n== Done $(date -u +%H:%M:%SZ)"
}

# The script arrives on standard input (ssh ... "sh -s" < file); the steps must not read from it.
main < /dev/null
