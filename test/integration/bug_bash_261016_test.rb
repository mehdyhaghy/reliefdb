require "test_helper"

# Bug bash 261016 items -024 to -030.
class BugBash261016Test < ActionDispatch::IntegrationTest
  def sign_in(login, password)
    post login_user_index_path, params: { user: { login: login, password: password } }
  end

  test "campaign cards show when the campaign started and when it last changed (261016-024, -025)" do
    shelter = Shelter.first
    shelter.update_columns(updated_at: Time.zone.local(2026, 9, 30, 12))
    campaign = Campaign.create!(name: "2025 Texas Flooding", status: "active", started_on: Date.new(2025, 7, 4))
    campaign.memberships.create!(shelter:).update_columns(updated_at: Time.zone.local(2026, 8, 1, 12))
    get "/campaigns"
    assert_select ".campaign-card", text: /2025 Texas Flooding/ do
      assert_select ".campaign-meta span", "Started Jul 4, 2025"
      assert_select ".campaign-meta span", "Updated Sep 30, 2026"
    end
  end

  test "the facility type colors start open (261016-026)" do
    get "/facilities/list"
    assert_select "details.facility-type-legend-details[open]"
  end

  test "signing in after someone else does not land on their forbidden page (261016-027)" do
    get "/admin/users"
    assert_redirected_to controller: "/user", action: "login"
    member = User.new(login: "danny", firstname: "Danny", lastname: "Test", email: "danny@example.test", verified: 1, deleted: 0, priv_read: true)
    member.change_password("danny-password-123")
    member.save!(validate: false)
    sign_in("danny", "danny-password-123")
    assert_redirected_to "/facilities/list"
    # Opening it on purpose still says so.
    get "/admin/users"
    assert_response :forbidden
  end

  test "a remembered page the new account may open is still where sign-in goes" do
    get "/admin/users"
    sign_in("bob", "atest")
    assert_redirected_to %r{/admin/users\z}
  end

  test "signing in and out clears the tab's remembered list settings (261016-027)" do
    sign_in("bob", "atest")
    follow_redirect!
    assert_match(/sessionStorage\.removeItem/, response.body)
    get "/facilities/list"
    assert_no_match(/sessionStorage\)\.filter/, response.body)
    get logout_user_index_path(return_to: "/campaigns")
    follow_redirect!
    assert_match(/sessionStorage\.removeItem/, response.body)
  end

  test "list maps count the listed facilities without a map position (261016-025, -030)" do
    Shelter.first.update_columns(latitude: nil, longitude: nil, state: "TX")
    get "/map/facilities", params: { from_list: 1 }
    data = JSON.parse(response.body)
    assert_operator data["unmapped"], :>=, 1
    assert_not_includes data["ids"], Shelter.first.id
    get "/map/facilities"
    assert_equal 0, JSON.parse(response.body)["unmapped"]
    get "/facilities/list"
    assert_select ".list-map-summary"
    assert_select "[data-list-map-unmapped-value*='have no map position']"
  end

  test "list maps follow the Availability list's category and kind filters (261016-030)" do
    medical = Category.create!(name: "Medical Supplies")
    item = Item.create!(name: "Bandages")
    item.categories << medical
    clinic, other = Shelter.where.not(latitude: nil).first(2)
    clinic ||= Shelter.first.tap { |s| s.update_columns(latitude: 42.36, longitude: -71.06) }
    Surplus.create!(shelter: clinic, item:, surplus_individual: 5)
    grid = { "categories.name" => { filterType: "text", type: "contains", filter: "Medical" } }.to_json
    get "/map/facilities", params: { from_list: 1, grid_filters: grid, avail_need: "Surplus" }
    ids = JSON.parse(response.body)["ids"]
    assert_includes ids, clinic.id
    assert_not_includes ids, other.id if other
    get "/map/facilities", params: { from_list: 1, grid_filters: grid, avail_need: "Need" }
    assert_not_includes JSON.parse(response.body)["ids"], clinic.id
  end

  test "Larger map keeps the list's category and available/needed choice, and View list brings them back (261016-030)" do
    grid = { "categories.name" => { filterType: "text", type: "contains", filter: "Medical" } }.to_json
    get "/map", params: { from_list: 1, grid_filters: grid, avail_need: "Surplus", q: "boston" }
    assert_redirected_to map_path(q: "boston", category: "Medical", kind: "Surplus")
    follow_redirect!
    assert_select "[data-facility-map-category-value=Medical][data-facility-map-kind-value=Surplus]"
    assert_select ".map-campaign-filter strong", "Medical · Available"
    get "/map/list", params: { q: "boston", category: "Medical", kind: "Surplus" }
    target = URI.parse(response.location)
    assert_equal "/conditions/list", target.path
    query = Rack::Utils.parse_query(target.query)
    assert_equal "Surplus", query["avail_need"]
    assert_equal "Medical", JSON.parse(query["grid_filters"]).dig("categories.name", "filter")
  end
end
