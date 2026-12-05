require "test_helper"

class AdminStatsTest < ActionDispatch::IntegrationTest
  def sign_in(admin:)
    users(:bob).update_columns(priv_admin: admin)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "only admins can see visitor stats" do
    get "/admin/stats"
    assert_response :redirect
    sign_in(admin: false)
    get "/admin/stats"
    assert_response :forbidden
  end

  test "dashboard with date presets, custom dates, tiles, chart and panels" do
    shelter = Shelter.first
    visit = StatVisit.create!(visitor_key: "k", started_at: 1.hour.ago, ended_at: 50.minutes.ago, pageviews: 2,
                              entry_path: "/campaigns", exit_path: "/shelters/#{shelter.id}", referrer_host: "facebook.com", country: "US", language: "es",
                              browser: "Safari", os: "iOS", device: "Mobile")
    StatPageview.create!(stat_visit_id: visit.id, occurred_at: 1.hour.ago, path: "/campaigns")
    StatPageview.create!(stat_visit_id: visit.id, occurred_at: 50.minutes.ago, path: "/shelters/#{shelter.id}")
    sign_in(admin: true)
    get "/admin/list"
    assert_select "a[href='/admin/stats']"
    # Opens on today with staff visits hidden (bug bash 261017-023).
    get "/admin/stats"
    assert_response :success
    assert_select ".stats-preset.is-current", "Today"
    assert_select "form.stats-staff input[type=checkbox][name=staff][value=show]:not([checked])"
    get "/admin/stats", params: { range: "7d", staff: "show" }
    assert_select "form.stats-staff input[type=checkbox][checked]"
    assert_select "form.stats-staff input[type=hidden][name=range][value='7d']"
    get "/admin/stats", params: { range: "28d" }
    assert_select ".stats-preset.is-current", "Last 28 days"
    assert_select "input[type=date][name=from]"
    assert_select ".stat-tile", 6
    assert_select ".stat-tile", text: /Page views\s*2/
    assert_select "svg.stats-chart polyline.stats-visitors-line"
    assert_select ".stats-table a[href='/shelters/#{shelter.id}']", shelter.name
    assert_select ".stats-table td", "facebook.com"
    assert_select "#stats-languages + .stats-table td", "Spanish (es)"
    get "/admin/stats", params: { range: "today" }
    assert_select "#stats-chart-heading", /per hour/
    get "/admin/stats", params: { from: 3.days.ago.to_date.iso8601, to: 2.days.ago.to_date.iso8601 }
    assert_select ".stats-preset.is-current", count: 0
    assert_select "p.muted", /No visits in this period/
  end

  test "before the log is connected the page says so" do
    sign_in(admin: true)
    get "/admin/stats"
    assert_select "p.muted", /No visitor data yet/
  end

  test "pages a signed-in admin or editor opens mark that browser's visitor key as staff, without consent; members' do not" do
    agent = "Mozilla/5.0 Test"
    sign_in(admin: true)
    get "/", headers: { "User-Agent" => agent }
    key = VisitorLogIngest.visitor_key("127.0.0.1", agent, Time.current)
    assert StatStaffKey.exists?(visitor_key: key)
    assert_no_difference -> { StatStaffKey.count } do
      get "/about", headers: { "User-Agent" => agent }
    end
    get logout_user_index_path
    StatStaffKey.delete_all
    users(:bob).update_columns(priv_admin: false, priv_write: false)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/", headers: { "User-Agent" => agent }
    assert_equal 0, StatStaffKey.count
  end
end
