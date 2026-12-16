require "json"

# Reads new lines of Pingap's access log into visits and page views for Admin › Visitor stats.
# Pingap writes one JSON object a line, a file a day (deploy/pingap/production.toml). Only page
# loads by people count: the requests a page makes (map data, grid pages, assets), bots and
# prefetches are left out. No address or user agent is stored: a visitor is a hash of both
# with a salt that changes daily, so people are counted once a day and can not be followed.
class VisitorLogIngest
  LOG_DIR = ENV.fetch("VISITOR_LOG_DIR", "/pingap-logs")
  FILE_PATTERN = "access.log.*".freeze
  # Pingap compresses a day's file with zstd two days after it rolls (log_compress_* in
  # deploy/pingap/production.toml). By then the 5-minute import has read it; only a rebuild or a
  # staff address check reads it again, through the zstd command.
  COMPRESSED = ".zst".freeze
  # A new visit starts after this long without a page view, as in Google Analytics.
  VISIT_GAP = 30.minutes
  RETENTION = 400.days
  CHUNK = 4.megabytes
  # Pages that are not part of the public site, and requests that are not pages.
  SKIPPED_PREFIXES = %w[/admin /assets /api/ /rails/ /up /cable /map/facilities /map/details /map/locate /map/reverse].freeze
  # BrowserCheck answers a page load with a query string and no cookie with a tiny page that sets
  # the cookie and reloads: crawlers get only that page, people get it once a day. It is not the
  # page asked for, so it is not a page view. On 2026-12-14 it was 90% of the page views counted
  # (533,733 of 590,695); it is under 400 bytes compressed and under 1 KB plain, while every real
  # page with a query string was over 2 KB.
  CHECK_PAGE_MAX_BYTES = 1500
  # Visits are staff, and Admin › Visitor stats can leave them out, when a signed-in admin or editor
  # used that browser that day (StatStaffKey, recorded by the app; bug bash 261108-001) or when they
  # come from the addresses in Admin › Settings › Visitor stats (testers' connections).
  OS_NAMES = { ios: "iOS", android: "Android", windows: "Windows", mac: "macOS", linux: "Linux", chrome_os: "ChromeOS" }.freeze

  def self.zone = ActiveSupport::TimeZone[ENV.fetch("STATS_TIME_ZONE", "Eastern Time (US & Canada)")]

  def self.available? = File.directory?(LOG_DIR)

  # A visitor for one day: a hash of the address and browser with a secret salt. The app computes it
  # for signed-in staff from the same address and user agent Pingap logs.
  def self.visitor_key(ip, agent, time)
    @salt ||= Rails.application.key_generator.generate_key("visitor stats", 32)
    OpenSSL::HMAC.hexdigest("SHA256", @salt, [ time.in_time_zone(zone).to_date.iso8601, ip, agent ].join("|")).first(32)
  end

  def initialize(dir: LOG_DIR, now: Time.current)
    @dir = dir
    @now = now
    @visits = {}
    @staff_ranges = SiteSetting.current.staff_ip_ranges
  end

  # Returns how many page views were added.
  def run
    added = log_files.reject { |path| path.end_with?(COMPRESSED) }.sum { |path| ingest_file(path) }
    mark_staff_keys
    prune
    added
  end

  # Marks as staff the visits from browsers a signed-in admin or editor used, including the ones
  # counted before they signed in that day; returns how many changed.
  def mark_staff_keys
    StatVisit.where(staff: false, started_at: (@now - StatStaffKey::RETENTION).., visitor_key: StatStaffKey.select(:visitor_key)).update_all(staff: true)
  end

  # Marks as staff the past visits from the staff addresses that are still in the logs; returns how many changed.
  def mark_staff_ips
    return 0 if @staff_ranges.empty?
    keys = Set.new
    log_files.each do |path|
      each_line(path) do |line|
        next unless line.include?('"ip"')
        entry = JSON.parse(line) rescue next
        next unless entry.is_a?(Hash) && staff_ip?(entry["ip"])
        time = Time.iso8601(entry["time"].to_s) rescue next
        keys << visitor_key(entry["ip"], entry["user_agent"].to_s, time)
      end
    end
    keys.each_slice(1000).sum { |slice| StatVisit.where(visitor_key: slice, staff: false).update_all(staff: true) }
  end

  # Counts the kept access logs again from scratch, with today's rules: deletes the visits and
  # page views from the first day those logs cover and reads every log from its start, compressed
  # days first (they are the oldest). Older visits stay as they were. Returns [first day, page
  # views added].
  def rebuild
    files = log_files
    return [ nil, 0 ] if files.empty?
    first_day = files.filter_map { |path| Date.iso8601(path[/(\d{4}-\d{2}-\d{2})(?:#{Regexp.escape(COMPRESSED)})?\z/o, 1].to_s) rescue nil }.min
    return [ nil, 0 ] unless first_day
    # Log files are named by UTC day; visits are kept by time, so start at that UTC midnight.
    since = Time.utc(first_day.year, first_day.month, first_day.day)
    StatPageview.where(occurred_at: since..).in_batches(of: 20_000).delete_all
    StatPageview.where(stat_visit_id: StatVisit.where(started_at: since..).select(:id)).in_batches(of: 20_000).delete_all
    StatVisit.where(started_at: since..).in_batches(of: 20_000).delete_all
    StatLogCursor.where(file_name: files.map { |path| File.basename(path) }).update_all(position: 0)
    compressed = files.select { |path| path.end_with?(COMPRESSED) }.sum do |path|
      added = 0
      each_line(path) { |line| added += 1 if record(line) }
      added
    end
    [ first_day, compressed + run ]
  end

  private

  def log_files = Dir.glob(File.join(@dir, FILE_PATTERN)).sort

  # Every line of a log file, decompressing a .zst file as it is read.
  def each_line(path, &block)
    return File.foreach(path, encoding: Encoding::UTF_8, &block) unless path.end_with?(COMPRESSED)
    IO.popen([ "zstd", "-dcq", path ], encoding: Encoding::UTF_8) { |io| io.each_line(&block) }
    raise IOError, "zstd could not read #{File.basename(path)}" unless $?.success?
  end

  def staff_ip?(ip)
    return false if @staff_ranges.empty? || ip.blank?
    address = IPAddr.new(ip.to_s)
    @staff_ranges.any? { |range| range.include?(address) }
  rescue IPAddr::Error
    false
  end

  def ingest_file(path)
    added = 0
    loop do
      read, count = ingest_chunk(path)
      added += count
      break if read.zero?
    end
    added
  end

  # Reads up to CHUNK bytes of whole lines past the file's cursor: [bytes read, page views added].
  def ingest_chunk(path)
    StatLogCursor.transaction do
      cursor = StatLogCursor.lock.find_or_create_by!(file_name: File.basename(path))
      size = File.size(path)
      cursor.position = 0 if size < cursor.position
      data = size > cursor.position ? File.open(path, "rb") { |file| file.seek(cursor.position) && file.read([ size - cursor.position, CHUNK ].min) } : ""
      # Only whole lines: Pingap may be writing the last one.
      last = data.rindex("\n")
      next [ 0, 0 ] unless last
      added = data[0..last].force_encoding(Encoding::UTF_8).each_line.count { |line| record(line) }
      cursor.update!(position: cursor.position + last + 1)
      [ last + 1, added ]
    end
  end

  def record(line)
    entry = JSON.parse(line)
    return false unless entry.is_a?(Hash) && page_load?(entry)
    agent = entry["user_agent"].to_s
    browser = Browser.new(agent)
    return false if browser.bot? || !agent.start_with?("Mozilla/") || !ClientFingerprint.browser_tls?(entry)
    time = Time.iso8601(entry["time"].to_s)
    path = page_path(entry["uri"])
    return false unless path

    key = visitor_key(entry["ip"], agent, time)
    visit = open_visit(key, time)
    if visit
      visit.pageviews += 1
      if time >= visit.ended_at
        visit.ended_at = time
        visit.exit_path = path
      end
    else
      visit = @visits[key] = StatVisit.create!(
        visitor_key: key, started_at: time, ended_at: time, pageviews: 1, entry_path: path, exit_path: path, staff: staff_ip?(entry["ip"]),
        referrer_host: referrer_host(entry["referer"], entry["host"]), country: IpCountryRange.country_for(entry["ip"]), language: language(entry["lang"]),
        browser: browser.name.to_s.first(40), os: OS_NAMES.fetch(browser.platform.id, browser.platform.name.to_s).first(40),
        device: browser.device.tablet? ? "Tablet" : browser.device.mobile? ? "Mobile" : "Desktop", client: ClientFingerprint.for(entry))
    end
    visit.save! if visit.changed?
    StatPageview.create!(stat_visit_id: visit.id, occurred_at: time, path: path)
    true
  rescue JSON::ParserError, ArgumentError
    false
  end

  # A page the visitor opened: not a request made by a page, a prefetch or an error.
  def page_load?(entry)
    status = entry["status"].to_i
    type = entry["type"].to_s
    dest = entry["dest"]
    return false unless entry["method"] == "GET" && (status.between?(200, 299) || status == 304)
    return false if entry["requested_with"].to_s.casecmp?("XMLHttpRequest") || entry["purpose"].to_s.include?("prefetch")
    return false unless dest.nil? || dest == "document"
    return false if status == 200 && entry["uri"].to_s.include?("?") && entry["size"].to_i < CHECK_PAGE_MAX_BYTES
    type.start_with?("text/html", "application/pdf") || (type.empty? && status == 304 && dest == "document")
  end

  # The path without its query (searches stay private); nil for pages that are not counted.
  def page_path(uri)
    path = URI.parse(uri.to_s).path.to_s
    path = path.chomp("/") if path.length > 1
    return if path.empty? || SKIPPED_PREFIXES.any? { |prefix| path == prefix || path.start_with?(prefix.end_with?("/") ? prefix : "#{prefix}/") }
    path.first(500)
  rescue URI::InvalidURIError
    nil
  end

  def visitor_key(ip, agent, time) = self.class.visitor_key(ip, agent, time)

  def open_visit(key, time)
    visit = @visits[key] || StatVisit.where(visitor_key: key).where(ended_at: (time - VISIT_GAP)..).order(ended_at: :desc).first
    @visits[key] = visit if visit
    visit if visit && time - visit.ended_at <= VISIT_GAP && visit.started_at - time <= VISIT_GAP
  end

  # Another site that linked here; nil for direct visits and links within the site.
  # The browser's first language ("es-MX,es;q=0.9,en;q=0.8" -> "es"), for the Languages panel.
  def language(header)
    header.to_s.split(",").first.to_s.split(";").first.to_s.strip.downcase.split("-").first.to_s[/\A[a-z]{2,3}\z/]
  end

  def referrer_host(referer, host)
    ref = URI.parse(referer.to_s).host.to_s.downcase.delete_prefix("www.")
    own = host.to_s.downcase.split(":").first.to_s.delete_prefix("www.")
    ref.presence && ref != own ? ref.first(255) : nil
  rescue URI::InvalidURIError
    nil
  end

  def prune
    StatVisit.where(started_at: ...(@now - RETENTION)).in_batches.delete_all
    StatStaffKey.where(created_at: ...(@now - StatStaffKey::RETENTION)).delete_all
    present = log_files.map { |path| File.basename(path) }
    StatLogCursor.where.not(file_name: present).where(updated_at: ...(@now - 60.days)).delete_all
  end
end
