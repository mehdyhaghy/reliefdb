#!/bin/sh
# Read-only report for bug bash item 261108-001: whose visit today's Visitor stats counted, and
# whether it was marked staff. Shows today's visits, sign-ins, facility changes and the matching
# log entries. Addresses show only as a short hash.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_261108_visit.sh
set -eu
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"

echo "== Rails log: changes (POST/PATCH/PUT/DELETE) in the last 24h, per 10 minutes (UTC)"
$dc logs --since 24h --no-log-prefix web 2>&1 | grep -E 'Started (POST|PATCH|PUT|DELETE) ' \
  | sed -E 's/^([0-9T:-]{15}).*Started ([A-Z]+) "([^"?]*).*/\1 \2 \3/' \
  | sed -E 's#/[0-9]+#/:id#g' | sort | uniq -c | tail -n 60 || echo "(none)"

$dc exec -T web bin/rails runner - <<'RUBY'
require "json"
zone = VisitorLogIngest.zone
day = zone.today
range = zone.local(day.year, day.month, day.day).all_day
hash = ->(ip) { Digest::SHA256.hexdigest(ip.to_s).first(6) }
utc = ->(t) { t&.utc&.strftime("%H:%M:%S") }

puts "\n== Visits today (#{day}, #{zone.name}); times UTC"
StatVisit.where(started_at: range).order(:started_at).each do |v|
  puts [ "#{utc.(v.started_at)}-#{utc.(v.ended_at)}", "pages=#{v.pageviews}", "staff=#{v.staff}", v.browser, v.os, v.device,
         v.country, "in=#{v.entry_path}", "out=#{v.exit_path}" ].join(" | ")
end

puts "\n== Accounts signed in during the last 48h"
User.where("logged_in_at > ?", 48.hours.ago).order(:logged_in_at).each do |u|
  puts [ u.login, "admin=#{!!u.priv_admin}", "write=#{!!u.priv_write}", "signed in #{u.logged_in_at.utc.iso8601}" ].join(" | ")
end

puts "\n== Facility and other changes today, by account (histories)"
History.where(timestamp: range).group(:updated_by_id, :objtype)
  .pluck(:updated_by_id, :objtype, Arel.sql("COUNT(*)"), Arel.sql("MIN(timestamp)"), Arel.sql("MAX(timestamp)")).each do |uid, type, n, first, last|
  login = User.find_by(id: uid)&.login || "user #{uid}"
  puts [ login, type, "changes=#{n}", "#{first.utc.iso8601} to #{last.utc.iso8601}" ].join(" | ")
end

staff_ranges = SiteSetting.current.staff_ip_ranges
staff_ip = ->(ip) { (a = IPAddr.new(ip.to_s) rescue nil) && staff_ranges.any? { |r| r.include?(a) } }
dir = VisitorLogIngest::LOG_DIR
files = [ day - 1, day, day + 1 ].map { |d| File.join(dir, "access.log.#{d}") }.select { |f| File.exist?(f) }
groups = Hash.new { |h, k| h[k] = { n: 0, writes: 0, pages: 0, first: nil, last: nil, staff: Hash.new(0), agents: Set.new, logins: [] } }
files.each do |path|
  File.foreach(path, encoding: Encoding::UTF_8) do |line|
    e = JSON.parse(line) rescue next
    t = Time.iso8601(e["time"].to_s) rescue next
    next unless range.cover?(t) && e["status"].to_i < 400
    g = groups[e["ip"]]
    g[:n] += 1
    g[:writes] += 1 if %w[POST PATCH PUT DELETE].include?(e["method"])
    g[:pages] += 1 if e["dest"] == "document" && e["type"].to_s.start_with?("text/html")
    g[:first] ||= t
    g[:last] = t
    g[:staff][e["staff"].inspect] += 1
    g[:agents] << Browser.new(e["user_agent"].to_s).then { |b| "#{b.name} #{b.version} / #{b.platform.name}" }
    g[:logins] << utc.(t) if e["method"] == "POST" && e["uri"].to_s.start_with?("/user/login") && e["status"].to_i.between?(300, 399)
  end
end
puts "\n== Access log today, connections with any successful request (most requests first)"
groups.sort_by { |_, g| -g[:n] }.first(15).each do |ip, g|
  puts [ "who=#{hash.(ip)}", "staff_ip=#{!!staff_ip.(ip)}", "requests=#{g[:n]}", "page loads=#{g[:pages]}", "changes=#{g[:writes]}",
         "#{utc.(g[:first])}-#{utc.(g[:last])}", "staff cookie=#{g[:staff].inspect}", "sign-ins=#{g[:logins].inspect}",
         g[:agents].first(3).join("; ") ].join(" | ")
end
puts "staff addresses set: #{staff_ranges.size}"
RUBY
