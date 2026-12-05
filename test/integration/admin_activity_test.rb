require "test_helper"

class AdminActivityTest < ActionDispatch::IntegrationTest
  def sign_in(admin:)
    users(:bob).update_columns(priv_admin: admin)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "only admins can see activity" do
    get "/admin/activity"
    assert_response :redirect
    sign_in(admin: false)
    get "/admin/activity"
    assert_response :forbidden
  end

  test "dashboard shows tiles, recent changes and top searches" do
    SearchTerm.track("facilities", "  Water ")
    SearchTerm.track("facilities", "water")
    sign_in(admin: true)
    shelter = Shelter.first
    patch shelter_path(shelter), params: { shelter: { name: shelter.name, hours: "Mon-Fri" } }
    get "/admin/activity"
    assert_response :success
    assert_select ".stat-tile", minimum: 6
    assert_select ".activity-feed .history-desc", text: /Mon-Fri/
    assert_select ".ranked-list li", text: /water.*2/m
  end

  test "facility searches are counted once per search, not per grid page" do
    get "/facilities/list", params: { q: "Gulfport" }
    get "/facilities/list", params: { q: "Gulfport", page: 2 }, xhr: true
    assert_equal 1, SearchTerm.find_by(source: "facilities", term: "gulfport").searches_count
  end

  test "admin dashboard links to every admin tool" do
    sign_in(admin: true)
    get "/admin/list"
    [ "/admin/activity", "/admin/users", "/quick/start/edit", "/faq_entries/list", "/resources/list", "/admin/backups" ].each do |href|
      assert_select "a[href='#{href}']", { minimum: 1 }, href
    end
  end
end
