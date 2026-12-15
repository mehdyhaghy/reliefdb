require "test_helper"

class VisitorStatsReportTest < ActiveSupport::TestCase
  setup do
    @zone = ActiveSupport::TimeZone["Eastern Time (US & Canada)"]
    @today = Date.new(2026, 10, 15)
  end

  def visit(key, at, pages: [ "/" ], minutes: 0, **attrs)
    started = @zone.parse(at)
    visit = StatVisit.create!(visitor_key: key, started_at: started, ended_at: started + minutes.minutes, pageviews: pages.size,
                              entry_path: pages.first, exit_path: pages.last, **attrs)
    pages.each_with_index { |path, i| StatPageview.create!(stat_visit_id: visit.id, occurred_at: started + i.minutes, path: path) }
    visit
  end

  def report(params) = VisitorStatsReport.new(params, zone: @zone, today: @today)

  test "parts of the report are kept for a few minutes per range and staff choice" do
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    visit("a", "2026-10-15 09:00", pages: [ "/", "/about" ], minutes: 3)
    first = report({})
    assert_equal [ 1, 1, 2 ], [ first.totals.visitors, first.totals.visits, first.totals.pageviews ]
    assert_equal 2, first.series.sum { |_, _, views| views }
    first.top_pages && first.browsers

    visit("b", "2026-10-15 10:00")
    again = report({})
    assert_equal 1, again.totals.visits, "kept until the next log read"
    assert_kind_of VisitorStatsReport::Totals, again.totals
    assert_equal first.series, again.series
    assert_equal 2, report(staff: "show").totals.visits, "another staff choice is its own entry"
    assert_equal 2, report(range: "7d").totals.visits, "another range is its own entry"
  ensure
    Rails.cache = original
  end

  test "presets and custom ranges, with the period before for comparison" do
    assert_equal [ "today", @today, @today ], report({}).then { |r| [ r.preset, r.from, r.to ] }
    seven = report(range: "7d")
    assert_equal [ Date.new(2026, 10, 9), @today, Date.new(2026, 10, 2), Date.new(2026, 10, 8) ], [ seven.from, seven.to, seven.previous_from, seven.previous_to ]
    last_month = report(range: "last_month")
    assert_equal [ Date.new(2026, 9, 1), Date.new(2026, 9, 30) ], [ last_month.from, last_month.to ]
    custom = report(from: "2026-10-20", to: "2026-10-01")
    assert_equal [ "custom", Date.new(2026, 10, 1), @today ], [ custom.preset, custom.from, custom.to ]
    assert_equal [ Date.new(2025, 9, 11), @today ], report(from: "2020-01-01", to: "2026-10-15").then { |r| [ r.from, r.to ] }
  end

  test "totals, change, daily and hourly series and top lists" do
    visit "a", "2026-10-14 09:00", pages: [ "/", "/campaigns" ], minutes: 4, referrer_host: "google.com", country: "US", device: "Mobile"
    visit "a", "2026-10-14 13:00", pages: [ "/campaigns" ], country: "US", device: "Mobile"
    visit "b", "2026-10-15 23:30", pages: [ "/shelters/1" ], country: "NP", device: "Desktop"
    visit "c", "2026-10-06 10:00", pages: [ "/" ]
    week = report(range: "7d")
    totals = week.totals
    # Duration counts only the two-page visit (4 minutes); one-page visits have none to measure.
    assert_equal [ 2, 3, 4, 1.3, 240, 67 ], [ totals.visitors, totals.visits, totals.pageviews, totals.pages_per_visit, totals.avg_duration, totals.bounce_rate ]
    assert_equal 100, week.change(:visitors)
    assert_equal 7, week.series.size
    assert_equal [ @zone.local(2026, 10, 14), 1, 3 ], week.series[5]
    assert_equal [ 1, 1 ], week.series[6][1..]
    assert_equal [ "/campaigns", 2, 1 ], week.top_pages.first
    assert_includes week.referrers, [ "google.com", 1, 1 ]
    assert_equal [ "US", 2, 1 ], week.countries.first
    today = report(range: "today")
    assert today.hourly?
    assert_equal 24, today.series.size
    assert_equal [ 1, 1 ], today.series[23][1..]
  end

  test "runs without parallel workers, and a query that runs out of time shows empty instead of failing" do
    visit "a", "2026-10-15 09:00"
    settings = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| settings << payload[:sql] if payload[:sql].start_with?("SET LOCAL") }
    assert_equal 1, report({}).totals.visits
    ActiveSupport::Notifications.unsubscribe(sub)
    assert_includes settings, "SET LOCAL max_parallel_workers_per_gather = 0"
    assert_includes settings, "SET LOCAL statement_timeout = '#{VisitorStatsReport::QUERY_TIME_LIMIT}'"

    slow = report({})
    tries = 0
    slow.define_singleton_method(:visits) { tries += 1; raise ActiveRecord::QueryCanceled, "canceling statement due to statement timeout" }
    slow.load
    assert slow.incomplete?
    assert_equal 1, tries, "after one part runs out of time the others are not run"
    assert_equal [ 0, 0 ], [ slow.totals.visits, slow.previous_totals.visits ]
    assert_equal [ [], [], 0 ], [ slow.countries, slow.top_pages, slow.active_now ]
    assert_equal 24, slow.series.size
    assert_not report({}).load.incomplete?
  end

  test "staff visits are left out unless shown" do
    visit "a", "2026-10-14 09:00"
    visit "s", "2026-10-14 10:00", pages: [ "/admin-ish", "/" ], staff: true
    assert_equal 2, report(range: "7d", staff: "show").totals.visits
    hidden = report(range: "7d")
    assert hidden.hide_staff?
    assert_equal [ 1, 1 ], [ hidden.totals.visits, hidden.totals.pageviews ]
    assert_equal [ "/", 1, 1 ], hidden.top_pages.first
  end
end
