# Read-only report: when the tester accounts (ccc_user_*) last signed in, what they changed, and
# the sign-in requests in the access logs closest to that time (address and browser), so a sign-in
# can be matched to a person.
#   bin/rails runner script/report_tester_logins.rb [login]
require "json"

pattern = ARGV.first || "ccc_user_%"
users = User.where("login LIKE ?", pattern).order(:login).to_a
abort "No users match #{pattern}" if users.empty?

zone = VisitorLogIngest.zone
fmt = ->(time) { time ? time.in_time_zone(zone).strftime("%Y-%m-%d %H:%M:%S %Z") : "never" }

# Every sign-in POST in the access logs; a redirect (302/303) is a successful one.
logins = []
Dir.glob(File.join(VisitorLogIngest::LOG_DIR, VisitorLogIngest::FILE_PATTERN)).sort.each do |path|
  File.foreach(path) do |line|
    next unless line.include?("/user/login")
    entry = JSON.parse(line) rescue next
    next unless entry["method"] == "POST" && entry["uri"].to_s.start_with?("/user/login")
    time = (Time.iso8601(entry["time"].to_s) rescue nil) or next
    logins << { time:, ip: entry["ip"], status: entry["status"].to_i, agent: entry["user_agent"].to_s }
  end
end
puts "Access logs: #{logins.size} sign-in attempts#{logins.empty? ? " (no logs in #{VisitorLogIngest::LOG_DIR})" : ""}"

users.each do |user|
  puts
  puts "== #{user.login} (id #{user.id}) #{[ user.firstname, user.lastname ].compact.join(" ")} #{user.email}"
  puts "   created #{fmt.(user.created_at)} · updated #{fmt.(user.updated_at)} · last sign-in #{fmt.(user.logged_in_at)} · deleted #{user.deleted}"

  histories = History.where(updated_by_id: user.id).order(:timestamp)
  puts "   changes: #{histories.count}"
  histories.last(15).each do |h|
    puts "     #{fmt.(h.timestamp)} #{h.objtype} #{h.objid}#{h.was_new ? " (new)" : ""} #{h.update_desc.to_s.squish[0, 80]}"
  end
  owned = user.respond_to?(:shelters) ? user.shelters.pluck(:id, :name) : []
  puts "   facilities linked: #{owned.map { |id, name| "#{id} #{name}" }.join("; ")}" if owned.any?
  saved = Search.where(user_id: user.id).count
  puts "   saved searches: #{saved}" if saved.positive?

  next unless user.logged_in_at
  # The last sign-in is the successful POST closest to logged_in_at.
  near = logins.select { |l| (l[:time] - user.logged_in_at).abs < 120 && [ 302, 303 ].include?(l[:status]) }
  near = near.sort_by { |l| (l[:time] - user.logged_in_at).abs }
  if near.empty?
    puts "   no matching sign-in request in the logs"
  else
    near.first(3).each do |l|
      country = IpCountryRange.respond_to?(:country_for) ? IpCountryRange.country_for(l[:ip]) : nil
      puts "   sign-in request #{fmt.(l[:time])} from #{l[:ip]}#{country ? " (#{country})" : ""} #{Browser.new(l[:agent]).then { |b| "#{b.name} #{b.version} on #{b.platform.name}" }}"
    end
  end
end
