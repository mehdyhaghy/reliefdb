# Read-only report: which Firefox versions (and other old browsers) reach the site, from the
# Pingap access logs the web container reads for visitor stats. No addresses are printed.
#   bin/rails runner script/report_old_browsers.rb
require "json"

dir = VisitorLogIngest::LOG_DIR
files = Dir.glob(File.join(dir, VisitorLogIngest::FILE_PATTERN)).sort
abort "No access logs in #{dir}" if files.empty?

Row = Struct.new(:requests, :pages, :failed, :ips, :first, :last, :agent, :paths)
firefox = Hash.new { |hash, key| hash[key] = Row.new(0, 0, 0, Set.new, nil, nil, nil, Hash.new(0)) }
other_old = Hash.new(0)

files.each do |path|
  File.foreach(path) do |line|
    entry = JSON.parse(line) rescue next
    agent = entry["user_agent"].to_s
    next if agent.empty? || Browser.new(agent).bot?
    time = (Time.iso8601(entry["time"].to_s) rescue nil)
    if (version = agent[%r{Firefox/(\d+)}, 1])
      row = firefox[version.to_i]
      row.requests += 1
      row.ips << entry["ip"]
      row.first = time if time && (row.first.nil? || time < row.first)
      row.last = time if time && (row.last.nil? || time > row.last)
      row.agent ||= agent
      html = entry["type"].to_s.include?("html") || !entry["uri"].to_s.match?(/\.\w{2,5}(\?|\z)/)
      if html
        row.pages += 1
        row.paths[entry["uri"].to_s.split("?").first] += 1
      end
      row.failed += 1 if entry["status"].to_i >= 400
    elsif (chrome = agent[%r{Chrome/(\d+)}, 1]) && chrome.to_i < 90
      other_old["Chrome #{chrome}"] += 1
    elsif agent.include?("Safari/") && !agent.include?("Chrome") && (safari = agent[%r{Version/(\d+)}, 1]) && safari.to_i < 14
      other_old["Safari #{safari}"] += 1
    elsif agent.match?(/MSIE |Trident\//)
      other_old["Internet Explorer"] += 1
    end
  end
end

puts "Logs: #{files.size} files, #{files.map { |f| File.basename(f) }.minmax.join(' .. ')}"
puts "\nFirefox by major version (requests, page loads, 4xx/5xx, distinct visitors, first..last seen):"
firefox.sort.each do |version, row|
  puts format("  Firefox %-4d %7d req %6d pages %5d failed %4d visitors  %s .. %s", version, row.requests, row.pages, row.failed, row.ips.size,
              row.first&.to_date, row.last&.to_date)
end
puts "\nOldest Firefox versions in detail:"
firefox.sort.first(5).each do |version, row|
  puts "  Firefox #{version}: #{row.agent}"
  row.paths.sort_by { |_, count| -count }.first(5).each { |path, count| puts "    #{count}  #{path}" }
end
puts "\nOther old browsers (Chrome < 90, Safari < 14, Internet Explorer), requests:"
other_old.sort_by { |_, count| -count }.first(20).each { |name, count| puts "  #{name}: #{count}" }
puts "  none" if other_old.empty?
