# Replays GET paths through the app in-process and reports where the time goes: per route,
# per SQL statement, and a CPU (or, with PROFILE_MODE=object, allocation) profile of the Ruby
# code (stackprof).
#
#   RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 POSTGRES_HOST=127.0.0.1 POSTGRES_PORT=5433 \
#     POSTGRES_DB=relief_development bin/rails runner script/profile_requests.rb urls.txt [out_dir]
#
# urls.txt holds one path a line (e.g. sampled from the Pingap access log). Run against a restored
# copy of production data, never against production itself.
require "stackprof"

paths = File.readlines(ARGV.fetch(0), chomp: true).reject(&:empty?)
out_dir = ARGV[1] || "tmp/profile"
FileUtils.mkdir_p(out_dir)
host = Rails.application.config.hosts.first.to_s.presence || "localhost"
app = Rails.application
session = Rack::MockRequest.new(app)
route = ->(path) { path.sub(/\?.*/, "").sub(%r{\A/(es|fr|pt-br)(?=/|\z)}, "").gsub(/\d+/, ":id") }
get = ->(path) { session.get(path, "HTTP_HOST" => host, "HTTPS" => "on", "REMOTE_ADDR" => "10.#{rand(255)}.#{rand(255)}.#{rand(255)}") }

# Warm up: load code paths and caches so the profile shows steady state.
paths.first(50).each { |path| get.call(path) }

sql = Hash.new { |h, k| h[k] = [ 0, 0.0 ] }
current = nil
routes = Hash.new { |h, k| h[k] = { count: 0, ms: 0.0, sql_ms: 0.0, statuses: Hash.new(0) } }
# Five block arguments: a one-argument block would make Rails time CPU for every event, which
# itself shows up in the profile.
ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, started, finished, _id, payload|
  next if payload[:name] == "SCHEMA" || payload[:cached]
  duration = (finished - started) * 1000
  key = payload[:sql].gsub(/\$\d+|'[^']*'|\b\d+\b/, "?").gsub(/\s+/, " ").gsub(/(\?, )+\?/, "?…")[0, 220]
  sql[key][0] += 1
  sql[key][1] += duration
  routes[current][:sql_ms] += duration if current
end

# PROFILE_MODE=object samples allocations instead of CPU, to find what keeps the GC busy.
mode = ENV.fetch("PROFILE_MODE", "cpu").to_sym
StackProf.run(mode: mode, interval: mode == :object ? 50 : 1000, raw: true, out: File.join(out_dir, "cpu.dump")) do
  paths.each do |path|
    current = route.call(path)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status = get.call(path).status
    routes[current][:count] += 1
    routes[current][:ms] += (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000
    routes[current][:statuses][status] += 1
  end
end
current = nil

total_ms = routes.values.sum { |r| r[:ms] }
puts "== #{paths.size} requests, #{total_ms.round} ms (#{(total_ms / paths.size).round(1)} ms each)"
puts "== Routes by total time: count, total ms, avg ms, SQL share, statuses"
routes.sort_by { |_, r| -r[:ms] }.first(15).each do |name, r|
  printf("%6d %9.0f %7.1f %4.0f%%  %-40s %s\n", r[:count], r[:ms], r[:ms] / r[:count], 100 * r[:sql_ms] / r[:ms], name, r[:statuses].to_h)
end
puts "== SQL by total time: count, total ms, avg ms"
sql.sort_by { |_, (_, ms)| -ms }.first(15).each do |statement, (count, ms)|
  printf("%6d %9.0f %7.2f  %s\n", count, ms, ms / count, statement)
end
puts "== #{mode} profile (top frames by own samples): #{File.join(out_dir, 'cpu.dump')}"
StackProf::Report.new(Marshal.load(File.binread(File.join(out_dir, "cpu.dump")))).print_text(false, 30)
