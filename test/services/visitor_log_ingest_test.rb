require "test_helper"

class VisitorLogIngestTest < ActiveSupport::TestCase
  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1".freeze
  CHROME = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36".freeze

  setup { @dir = Dir.mktmpdir }
  teardown { FileUtils.rm_rf(@dir) }

  def line(time, uri, ip: "203.0.113.9", agent: IPHONE, status: 200, type: "text/html; charset=utf-8", dest: "document", referer: nil, **extra)
    { time: time, ip: ip, host: "reliefdb.org", method: "GET", uri: uri, status: status, size: 100, latency: 5, ja4: nil,
      user_agent: agent, referer: referer, dest: dest, requested_with: nil, purpose: nil, type: type }.merge(extra).to_json + "\n"
  end

  def write(name, *lines, mode: "w") = File.write(File.join(@dir, name), lines.join, mode: mode)
  def ingest = VisitorLogIngest.new(dir: @dir).run

  test "counts page loads by people and groups them into visits" do
    write "access.log.2026-10-15",
      line("2026-10-15T14:00:00.000Z", "/campaigns?type=disasters", referer: "https://www.google.com/search?q=relief"),
      line("2026-10-15T14:05:00.000Z", "/shelters/12", referer: "https://reliefdb.org/campaigns"),
      line("2026-10-15T14:05:01.000Z", "/facilities/list?page=2", requested_with: "XMLHttpRequest", dest: "empty"),
      line("2026-10-15T14:05:02.000Z", "/map/facilities", type: "application/json", dest: "empty"),
      line("2026-10-15T14:05:03.000Z", "/assets/application.css", type: "text/css", dest: "style"),
      line("2026-10-15T14:05:04.000Z", "/", agent: "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"),
      line("2026-10-15T14:05:05.000Z", "/", agent: "curl/8.1"),
      line("2026-10-15T14:05:06.000Z", "/", purpose: "prefetch"),
      line("2026-10-15T14:05:07.000Z", "/nope", status: 404),
      line("2026-10-15T14:05:08.000Z", "/admin/stats"),
      "not json\n",
      line("2026-10-15T15:00:00.000Z", "/about"),
      line("2026-10-15T15:01:00.000Z", "/", agent: CHROME, ip: "198.51.100.4")

    assert_equal 4, ingest
    visits = StatVisit.order(:started_at).to_a
    assert_equal [ 2, 1, 1 ], visits.map(&:pageviews)
    first = visits.first
    assert_equal [ "/campaigns", "/shelters/12" ], [ first.entry_path, first.exit_path ]
    assert_equal "google.com", first.referrer_host
    assert_equal [ "Safari", "iOS", "Mobile" ], [ first.browser, first.os, first.device ]
    assert_equal 300, (first.ended_at - first.started_at).to_i
    assert_equal first.visitor_key, visits.second.visitor_key, "a new visit after 30 minutes, same visitor that day"
    assert_equal [ "Chrome", "Windows", "Desktop" ], [ visits.last.browser, visits.last.os, visits.last.device ]
    assert_nil visits.last.referrer_host
    assert_not StatVisit.column_names.include?("ip")
  end

  test "a handshake without ALPN is not a browser, whatever its user agent says" do
    write "access.log.2026-12-10",
      line("2026-12-10T14:00:00.000Z", "/", agent: CHROME, ja4: "t13d311200_1d947a95fc68_7e1102d2036b"),
      line("2026-12-10T14:00:01.000Z", "/about", agent: IPHONE, ja4: "t13d131100_f57a46bbacb6_ab7e3b40a677"),
      line("2026-12-10T14:00:02.000Z", "/campaigns", agent: CHROME, ja4: "t13d1516h2_8daaf6152771_02713d6af862", ip: "198.51.100.7"),
      line("2026-12-10T14:00:03.000Z", "/networks", agent: CHROME, ja4: "t13d1516h1_8daaf6152771_02713d6af862", ip: "198.51.100.8"),
      line("2026-12-10T14:00:04.000Z", "/facilities/list", agent: IPHONE)

    assert_equal 3, ingest
    assert_equal %w[/campaigns /facilities/list /networks], StatPageview.order(:path).pluck(:path)
  end

  test "rebuild counts the kept logs again with the current rules and keeps older visits" do
    old = StatVisit.create!(visitor_key: "old", started_at: Time.utc(2026, 11, 1, 12), ended_at: Time.utc(2026, 11, 1, 12), pageviews: 1, entry_path: "/", exit_path: "/")
    write "access.log.2026-12-10",
      line("2026-12-10T14:00:00.000Z", "/", agent: CHROME, ja4: "t13d1516h2_8daaf6152771_02713d6af862"),
      line("2026-12-10T14:01:00.000Z", "/about", agent: CHROME, ja4: "t13d311200_1d947a95fc68_7e1102d2036b", ip: "198.51.100.9")
    # Counted before the ALPN rule: both lines, as if read by older code.
    fake = StatVisit.create!(visitor_key: "fake", started_at: Time.utc(2026, 12, 10, 14, 1), ended_at: Time.utc(2026, 12, 10, 14, 1), pageviews: 1, entry_path: "/about", exit_path: "/about")
    StatPageview.create!(stat_visit_id: fake.id, occurred_at: fake.started_at, path: "/about")
    ingest

    first_day, added = VisitorLogIngest.new(dir: @dir).rebuild
    assert_equal [ Date.new(2026, 12, 10), 1 ], [ first_day, added ]
    assert StatVisit.exists?(old.id)
    assert_not StatVisit.exists?(fake.id)
    assert_equal [ "/" ], StatPageview.pluck(:path)
    assert_equal 0, ingest, "the cursor is at the end again"
  end

  test "the import skips files Pingap compressed and a rebuild reads them" do
    write "access.log.2026-12-08", line("2026-12-08T14:00:00.000Z", "/about")
    system("zstd", "-q", "--rm", File.join(@dir, "access.log.2026-12-08"), exception: true)
    write "access.log.2026-12-10", line("2026-12-10T14:00:00.000Z", "/")
    assert_equal 1, ingest

    first_day, added = VisitorLogIngest.new(dir: @dir).rebuild
    assert_equal [ Date.new(2026, 12, 8), 2 ], [ first_day, added ]
    assert_equal %w[/ /about], StatPageview.order(:path).pluck(:path)
  end

  test "reads only new whole lines and never counts a line twice" do
    write "access.log.2026-10-15", line("2026-10-15T14:00:00.000Z", "/"), line("2026-10-15T14:01:00.000Z", "/campaigns").chomp
    assert_equal 1, ingest
    assert_equal 0, ingest
    write "access.log.2026-10-15", "\n", line("2026-10-15T14:02:00.000Z", "/about"), mode: "a"
    write "access.log.2026-10-16", line("2026-10-16T01:00:00.000Z", "/")
    assert_equal 3, ingest
    assert_equal 4, StatPageview.count
    assert_equal 0, ingest
  end

  test "visitors are counted once a day and not linked across days" do
    write "access.log.2026-10-15", line("2026-10-15T14:00:00.000Z", "/"), line("2026-10-16T14:00:00.000Z", "/")
    ingest
    assert_equal 2, StatVisit.distinct.count(:visitor_key)
  end

  test "old visits are removed after the retention period" do
    old = StatVisit.create!(visitor_key: "x", started_at: 401.days.ago, ended_at: 401.days.ago, pageviews: 1)
    StatPageview.create!(stat_visit_id: old.id, occurred_at: old.started_at, path: "/")
    ingest
    assert_not StatVisit.exists?(old.id)
    assert_equal 0, StatPageview.count
  end

  test "visits from browsers a signed-in admin or editor used that day are staff, from before signing in too" do
    travel_to Time.utc(2026, 10, 15, 16) do
      write "access.log.2026-10-15", line("2026-10-15T14:00:00.000Z", "/"), line("2026-10-15T14:01:00.000Z", "/about", ip: "198.51.100.7")
      assert_equal 2, ingest
      assert_equal 0, StatVisit.where(staff: true).count
      StatStaffKey.remember(VisitorLogIngest.visitor_key("203.0.113.9", IPHONE, Time.utc(2026, 10, 15, 15)))
      write "access.log.2026-10-15", line("2026-10-15T14:20:00.000Z", "/shelters/1"), mode: "a"
      assert_equal 1, ingest
      assert_equal [ true, false ], StatVisit.order(:started_at).pluck(:staff)
      assert_equal 2, StatVisit.order(:started_at).first.pageviews
    end
  end

  test "the browser's first language is kept for the Languages panel" do
    write "access.log.2026-10-18", line("2026-10-18T14:00:00.000Z", "/", lang: "es-MX,es;q=0.9,en;q=0.8"),
          line("2026-10-18T14:01:00.000Z", "/", ip: "198.51.100.7", lang: nil), line("2026-10-18T14:02:00.000Z", "/", ip: "198.51.100.8", lang: "*")
    ingest
    assert_equal [ "es", nil, nil ], StatVisit.order(:started_at).pluck(:language)
  end

  test "visits from the staff addresses in Admin › Settings are staff, past ones too" do
    write "access.log.2026-10-15", line("2026-10-15T14:00:00.000Z", "/", ip: "198.51.100.4"), line("2026-10-15T14:01:00.000Z", "/", ip: "203.0.113.9")
    assert_equal 2, ingest
    assert_equal 0, StatVisit.where(staff: true).count

    setting = SiteSetting.instance
    assert_not setting.update(staff_ips: "198.51.100.4\nnot-an-address")
    assert setting.update(staff_ips: "198.51.100.4\n2001:db8::/32")
    assert_equal 1, VisitorLogIngest.new(dir: @dir).mark_staff_ips
    assert_equal [ true, false ], StatVisit.order(:started_at).pluck(:staff)

    write "access.log.2026-10-15", line("2026-10-15T15:00:00.000Z", "/about", ip: "2001:db8::7", agent: CHROME), mode: "a"
    assert_equal 1, ingest
    assert StatVisit.order(:started_at).last.staff
  end
end
