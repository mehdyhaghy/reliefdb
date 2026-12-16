#!/bin/sh
# Read-only report for "the site feels slow": host load, memory and swap, container health, response
# times from the proxy's access log by hour, page and crawler, and the slowest requests in the app log.
# Addresses show as short hashes only. HOURS (default 24) sets how far back it looks.
# It cannot load the server: every step has a time limit that also ends the work inside the
# container, the access log is counted as it is read (memory stays small however many requests
# there are), and the app log is capped at MAX_LINES lines.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_slowness.sh
set -u
HOURS=${HOURS:-24}
MAX_LINES=${MAX_LINES:-300000}

main() {
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"
step() { echo "\n== $1"; }
limit() { timeout "$@" || echo "(step stopped or failed: exit $?)"; }
hide_addresses() { sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}(:[0-9]+)?/x.x.x.x/g; s/\[?([0-9a-fA-F]{1,4}:){2,7}[0-9a-fA-F]{0,4}\]?(:[0-9]+)?/x::x/g'; }

echo "== Host $(date -u +%Y-%m-%dT%H:%M:%SZ)"
uptime
echo "cores: $(nproc)"
free -m
df -h / | tail -n 1

step "Swap: devices, and how readily the kernel uses it (swappiness)"
swapon --show 2>/dev/null | grep . || echo "(no swap device or file)"
cat /proc/sys/vm/swappiness

step "CPU, swap in/out and disk wait, 5 seconds (si so = swap in/out; us sy id wa st = user, system, idle, disk wait, stolen)"
vmstat 1 5

step "Pressure: share of time tasks waited (last 10 s / 60 s / 5 min)"
for kind in cpu memory io; do echo "$kind: $(head -n 1 /proc/pressure/$kind 2>/dev/null)"; done

step "Largest processes by memory (RSS in kB)"
ps -eo rss,pcpu,etimes,comm --sort=-rss | head -n 10

step "Report processes left from an earlier run (should be none)"
pgrep -af "ruby -e" | grep -v pgrep | cut -c1-80 | grep . || echo "(none)"

step "Deployed revision"
git -C /opt/reliefdb-src.git log -1 --format='%h %cI %s' main 2>/dev/null | cut -c1-140

step "Containers"
limit 30 $dc ps --format '{{.Service}} {{.Image}} {{.Status}}'
for id in $(timeout 30 $dc ps -q); do
  docker inspect --format '{{.Name}} restarts={{.RestartCount}} oom_killed={{.State.OOMKilled}} started={{.State.StartedAt}}' "$id"
done
limit 30 docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}'

step "Out of memory kills in the kernel log (last ${HOURS}h)"
timeout 30 journalctl -k --since "-${HOURS}h" --no-pager 2>/dev/null | grep -iE "out of memory|oom-kill" | tail -n 10 | grep . || echo "(none)"

step "Database connections by state (count, oldest query in seconds), and size"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "select coalesce(state, 'background'), count(*), coalesce(max(extract(epoch from now() - query_start))::int, 0) from pg_stat_activity group by 1 order by 2 desc"
limit 20 $dc exec -T db psql -U relief_user -d relief_production -Atc "select pg_size_pretty(pg_database_size(current_database()))"

step "Proxy warnings and errors by kind (last ${HOURS}h, newest $MAX_LINES log lines)"
timeout 60 $dc logs --since "${HOURS}h" --tail "$MAX_LINES" --no-log-prefix pingap 2>&1 | grep -E " (WARN|ERROR) " |
  sed -E 's/^[^ ]+ //' | hide_addresses | sed -E 's/[0-9]+/N/g' | cut -c1-130 | sort | uniq -c | sort -rn | head -n 8

access_report() {
cat <<'RUBY'
require "json"
require "time"
require "digest"
require File.expand_path("app/services/client_fingerprint") # web's working folder is the app
hours = ENV.fetch("HOURS", "24").to_i
since = Time.now.utc - hours * 3600
since_text = since.iso8601
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + ENV.fetch("SECONDS", "150").to_i
group = ->(path) { path.gsub(%r{/\d+(?=/|$)}, "/:id").sub(%r{\A/(es|fr|pt-br)(?=/|\z)}, "/:lang")[0, 34] }
# Response times are counted in buckets about 10% wide, so memory does not grow with the request count.
bucket = ->(ms) { (Math.log(ms + 1) * 10).floor }
new_set = -> { { n: 0, buckets: Hash.new(0), max: 0, slow: 0, limited: 0, errors: 0 } }
add = lambda do |set, ms, status|
  set[:n] += 1
  set[:buckets][bucket.(ms)] += 1
  set[:max] = ms if ms > set[:max]
  set[:slow] += 1 if ms > 2000
  set[:limited] += 1 if status == 429
  set[:errors] += 1 if status >= 500
end
crawler = lambda do |agent|
  agent[/([\w.-]*(?:bot|crawler|spider|scraper|fetcher|slurp)[\w.-]*)/i, 1] || (agent.start_with?("Mozilla/") ? nil : agent[/\A[\w.-]+/] || "(no agent)")
end
by_hour = Hash.new { |h, k| h[k] = new_set.() }
by_page = Hash.new { |h, k| h[k] = new_set.() }
by_crawler = Hash.new { |h, k| h[k] = new_set.() }
people = new_set.()
assets = new_set.()
statuses = Hash.new(0)
who = Hash.new { |h, k| h[k] = [ 0, 0, "" ] }
# Client fingerprints (ClientFingerprint: the JA4 when direct, a header hash through Cloudflare):
# requests, distinct addresses (capped), and which agents sent them.
ja4s = Hash.new { |h, k| h[k] = { n: 0, ips: {}, agents: Hash.new(0), limited: 0 } }
slowest = []
total = 0
stopped = false
STDIN.each_line do |line|
  # Lines come newest first, so the first one older than the window ends the read.
  stamp = line[/"time":"([^"]+)"/, 1]
  break if stamp && stamp < since_text
  if (total % 5000).zero? && Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    stopped = true
    break
  end
  e = JSON.parse(line.scrub) rescue next
  next unless e.is_a?(Hash)
  t = Time.iso8601(e["time"].to_s) rescue next
  next if t < since
  total += 1
  path = e["uri"].to_s.split("?").first.to_s
  ms = e["latency"].to_s.to_f
  status = e["status"].to_i
  agent = e["user_agent"].to_s
  statuses[status] += 1
  visitor = who[e["ip"].to_s]
  visitor[0] += 1
  visitor[1] += 1 if status == 429
  visitor[2] = agent[0, 110]
  fp = ja4s[ClientFingerprint.for(e) || "(none)"]
  fp[:n] += 1
  fp[:limited] += 1 if status == 429
  fp[:ips][e["ip"].to_s] = true if fp[:ips].size < 5000
  fp[:agents][crawler.(agent) || "browser:" + agent[/(Firefox|Edg|OPR|Chrome|Safari)\/\d+/].to_s] += 1 if fp[:agents].size < 200
  next if path == "/up"
  if path.start_with?("/assets/")
    add.(assets, ms, status)
    next
  end
  add.(by_hour[t.strftime("%m-%d %H:00")], ms, status)
  add.(by_page[group.(path)], ms, status)
  bot = crawler.(agent)
  add.(bot ? by_crawler[bot[0, 34]] : people, ms, status)
  slowest << [ ms, t.strftime("%m-%d %H:%M:%S"), e["method"], path[0, 60], status, "#{e["size"]}B", bot || agent[0, 40] ]
  slowest = slowest.max_by(25, &:first) if slowest.size > 2000
end
puts "requests since #{since_text}: #{total}"
puts "STOPPED EARLY at the time limit: the oldest hours below are missing or partial. Run with a smaller HOURS." if stopped
exit if total.zero?
pct = lambda do |set, q|
  target = (set[:n] * q).ceil
  seen = 0
  set[:buckets].sort.each { |index, count| seen += count; return [ Math.exp((index + 1) / 10.0) - 1, set[:max] ].min.round if seen >= target }
  0
end
show = lambda do |label, set|
  format("%-34s n=%-7d p50=%-6d p95=%-6d p99=%-6d max=%-7d over2s=%-5d 429=%-6d 5xx=%d", label, set[:n], pct.(set, 0.5), pct.(set, 0.95), pct.(set, 0.99),
         set[:max], set[:slow], set[:limited], set[:errors])
end
puts "\n-- Response time in ms by hour (UTC), everything but /assets; percentiles are within 10%"
by_hour.sort.each { |hour, set| puts show.(hour, set) }
puts "\n-- People and crawlers (by the name in the user agent), 12 busiest"
puts show.("browsers", people)
by_crawler.sort_by { |_, set| -set[:n] }.first(12).each { |name, set| puts show.(name, set) }
puts "\n-- By page (numbers in the path folded to :id), 15 with the most requests over 2 s"
by_page.sort_by { |_, set| [ -set[:slow], -set[:n] ] }.first(15).each { |page, set| puts show.(page, set) }
puts "\n-- Assets"
puts show.("/assets/*", assets) if assets[:n].positive?
puts "\n-- 25 slowest requests"
slowest.max_by(25, &:first).each { |r| puts [ r[1], r[2], r[3], r[4], "#{r[0].round}ms", r[5], r[6] ].join(" | ") }
puts "\n-- Busiest addresses (hashed), 12 of #{who.size}"
who.sort_by { |_, v| -v[0] }.first(12).each do |ip, v|
  puts "who=#{Digest::SHA256.hexdigest(ip)[0, 6]} requests=#{v[0]} 429=#{v[1]} agent=#{v[2]}"
end
puts "\n-- Client fingerprints (JA4 direct, h_ header hash through Cloudflare), 12 busiest (addresses capped at 5000; agents = who sent it)"
ja4s.sort_by { |_, v| -v[:n] }.first(12).each do |fp, v|
  top = v[:agents].sort_by { |_, n| -n }.first(4).map { |a, n| "#{a}:#{n}" }.join(", ")
  puts "#{fp[0, 36]} requests=#{v[:n]} addresses=#{v[:ips].size}#{v[:ips].size >= 5000 ? "+" : ""} 429=#{v[:limited]} agents=#{top}"
end
puts "distinct fingerprints: #{ja4s.size}"
puts "\n-- Status codes"
puts statuses.sort.to_h
RUBY
}
step "Proxy access log (last ${HOURS}h)"
days=$(( (HOURS + 23) / 24 + 1 ))
timeout 180 $dc exec -T web timeout 170 sh -c "ls -1 /pingap-logs/access.log* | grep -v '[.]zst$' | sort -r | head -n $days | xargs tac" 2>/dev/null |
  limit 190 $dc exec -T -e HOURS="$HOURS" web nice -n 10 timeout 170 ruby -e "$(access_report)"

app_report() {
cat <<'RUBY'
requests = {}
done = []
errors = Hash.new(0)
samples = []
STDIN.each_line do |raw|
  line = raw.scrub
  if line.include?(" ERROR ") || line.include?(" FATAL ")
    errors[line[/\b([A-Z]\w+(?:::\w+)*(?:Error|Timeout|Exception|Invalid|NotFound))\b/, 1] || line.sub(/\A\S+ \S+ (\[[0-9a-f-]{36}\] )?/, "")[0, 60].gsub(/\d+/, "N")] += 1
    samples << line.strip.gsub(/\b(?:\d{1,3}\.){3}\d{1,3}\b/, "x.x.x.x")[0, 200]
    samples.shift if samples.size > 5
  end
  id = line[/\[([0-9a-f-]{36})\]/, 1] or next
  if (m = line.match(/Started (\w+) "([^"?]*)/))
    requests[id] = { verb: m[1], path: m[2] }
  elsif (m = line.match(/Processing by (\S+) as (\S+)/))
    (requests[id] ||= {})[:action] = "#{m[1]} #{m[2]}"
  elsif (m = line.match(/Completed (\d+) .*? in (\d+)ms/))
    r = requests.delete(id) || {}
    done << r.merge(at: line[0, 19], status: m[1].to_i, ms: m[2].to_i, db: line[/ActiveRecord: ([\d.]+)ms/, 1].to_f, queries: line[/\((\d+) quer/, 1].to_i,
                    views: line[/Views: ([\d.]+)ms/, 1].to_f, gc: line[/GC: ([\d.]+)ms/, 1].to_f)
  end
end
puts "completed requests in the app log: #{done.size}, from #{done.first&.dig(:at)} to #{done.last&.dig(:at)} UTC"
exit if done.empty?
pct = ->(values, q) { s = values.sort; s[((s.size - 1) * q).round] }
puts "\n-- By action, 15 with the most time spent (ms; db, queries and gc are averages)"
done.group_by { |r| r[:action].to_s }.sort_by { |_, set| -set.sum { |r| r[:ms] } }.first(15).each do |action, set|
  ms = set.map { |r| r[:ms] }
  puts format("%-46s n=%-6d p50=%-5d p95=%-6d max=%-6d db=%-6.0f queries=%-4.0f gc=%.0f", action[0, 46], set.size, pct.(ms, 0.5), pct.(ms, 0.95), ms.max,
              set.sum { |r| r[:db] } / set.size, set.sum { |r| r[:queries] }.to_f / set.size, set.sum { |r| r[:gc] } / set.size)
end
puts "\n-- 20 slowest requests in the app"
done.max_by(20) { |r| r[:ms] }.each do |r|
  puts [ r[:at], r[:verb], r[:path].to_s[0, 60], r[:action], r[:status], "#{r[:ms]}ms", "db=#{r[:db].round}ms", "queries=#{r[:queries]}", "views=#{r[:views].round}ms", "gc=#{r[:gc].round}ms" ].join(" | ")
end
puts "\n-- Error lines by kind, then the newest 5"
puts errors.empty? ? "(none)" : errors.sort_by { |_, n| -n }.first(12).map { |kind, n| "#{n}  #{kind}" }
puts samples
RUBY
}
step "App log (last ${HOURS}h, newest $MAX_LINES lines)"
timeout 90 $dc logs --since "${HOURS}h" --tail "$MAX_LINES" --no-log-prefix web 2>&1 |
  limit 120 $dc exec -T web nice -n 10 timeout 100 ruby -e "$(app_report)"
echo "\n== Done $(date -u +%H:%M:%SZ)"
}

# The script arrives on standard input (ssh ... "sh -s" < file); the steps must not read from it.
main < /dev/null
