#!/bin/sh
# Read-only report for bug bash item 261108-001 (Visitor stats show one visitor, with or without staff).
# Checks whether the access log is still written and read after the 2026-11-08 deploy.
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_visitor_stats.sh
set -eu
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"

echo "== Containers"
$dc ps --format '{{.Service}} {{.Image}} {{.Status}}'

echo "\n== Stats ingest lines in the web log (last 48h)"
$dc logs --since 48h web 2>&1 | grep -E "Visitor stats" | tail -n 15 || echo "(none)"

$dc exec -T web bin/rails runner - <<'RUBY'
require "json"
dir = VisitorLogIngest::LOG_DIR
zone = VisitorLogIngest.zone
puts "\n== Log dir #{dir} (available=#{VisitorLogIngest.available?}), stats zone #{zone.name}, now #{Time.current.utc.iso8601}"
files = Dir.glob(File.join(dir, "*")).sort
puts "files matching #{VisitorLogIngest::FILE_PATTERN}: #{Dir.glob(File.join(dir, VisitorLogIngest::FILE_PATTERN)).size}"
files.last(6).each { |f| puts "  #{File.basename(f)}  #{File.size(f)} bytes  mtime #{File.mtime(f).utc.iso8601}" }

puts "\n== Read cursors (newest 6)"
StatLogCursor.order(:file_name).last(6).each do |c|
  path = File.join(dir, c.file_name)
  size = File.exist?(path) ? File.size(path) : "missing"
  puts "  #{c.file_name}  position=#{c.position}  file size=#{size}  updated #{c.updated_at.utc.iso8601}"
end

newest = files.reverse.find { |f| File.file?(f) && File.size(f).positive? }
if newest
  ingest = VisitorLogIngest.new
  lines = File.readlines(newest, encoding: Encoding::UTF_8)
  bad = 0
  pages = 0
  staff_pages = 0
  missing = Hash.new(0)
  lines.each do |line|
    entry = JSON.parse(line) rescue (bad += 1; next)
    (bad += 1; next) unless entry.is_a?(Hash)
    %w[time ip method uri status user_agent dest type].each { |k| missing[k] += 1 unless entry.key?(k) }
    next unless ingest.send(:page_load?, entry)
    pages += 1
    staff_pages += 1 if entry["staff"].to_s == "1"
  end
  puts "\n== Newest file #{File.basename(newest)}: #{lines.size} lines, #{bad} not JSON, #{pages} page loads, #{staff_pages} with staff cookie"
  puts "keys missing (count of lines): #{missing.inspect}"
  sample = lines.last.to_s
  sample = (JSON.parse(sample).tap { |e| e["ip"] = "x.x.x.x"; e["user_agent"] = e["user_agent"].to_s.first(30) }.to_json rescue sample.first(300))
  puts "last line (ip hidden): #{sample}"

  # Each HTML page request in the last few hours and why it was or wasn't counted. The address shows
  # as a short hash only, so requests from one connection can be grouped.
  since = Time.current - 5.hours
  puts "\n== HTML page requests since #{since.utc.iso8601} (who = hashed address)"
  lines.each do |line|
    entry = JSON.parse(line) rescue next
    time = Time.iso8601(entry["time"].to_s) rescue next
    next if time < since || !entry["type"].to_s.start_with?("text/html")
    agent = entry["user_agent"].to_s
    path = ingest.send(:page_path, entry["uri"])
    reason =
      if !ingest.send(:page_load?, entry) then "not a page load"
      elsif Browser.new(agent).bot? || !agent.start_with?("Mozilla/") then "bot"
      elsif path.nil? then "skipped path"
      else "counted"
      end
    who = Digest::SHA256.hexdigest(entry["ip"].to_s).first(6)
    puts [ time.utc.strftime("%H:%M:%S"), entry["method"], URI.parse(entry["uri"].to_s).path.to_s.first(50), entry["status"],
           "dest=#{entry["dest"].inspect}", "staff=#{entry["staff"].inspect}", "staff_ip=#{ingest.send(:staff_ip?, entry["ip"])}",
           "who=#{who}", Browser.new(agent).name, reason ].join(" | ")
  end
end

puts "\n== Visits by day (stats zone), last 5 days"
4.downto(0) do |ago|
  day = zone.today - ago
  range = zone.local(day.year, day.month, day.day).all_day
  v = StatVisit.where(started_at: range)
  puts "  #{day}  visits=#{v.count}  visitors=#{v.distinct.count(:visitor_key)}  staff visits=#{v.where(staff: true).count}  page views=#{StatPageview.where(occurred_at: range).count}"
end
last = StatVisit.order(:started_at).last
puts "newest visit started #{last&.started_at&.utc&.iso8601.inspect}"
puts "newest page view #{StatPageview.maximum(:occurred_at)&.utc&.iso8601.inspect}"
puts "staff addresses set: #{SiteSetting.current.staff_ip_ranges.size}"
RUBY
