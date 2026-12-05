require "test_helper"

# Fixes from the October 2026 bug bash sheet.
class BugBashTest < ActionDispatch::IntegrationTest
  def sign_in(login = "bob", password = "atest")
    post login_user_index_path, params: { user: { login: login, password: password } }
  end

  test "availability list accepts a column filter with two states" do
    shelter = shelters(:first_shelter)
    shelter.update_columns(state: "MA")
    shelters(:another_shelter).update_columns(state: "NY")
    filters = { "shelters.state" => { filterType: "text", operator: "OR",
                                       conditions: [ { type: "equals", filter: "MA" }, { type: "equals", filter: "NY" } ] } }
    get "/conditions/listall", params: { grid_filters: filters.to_json }
    assert_response :success
    expected = Condition.joins(:shelter).where(shelters: { state: %w[MA NY] }).count
    assert_equal expected, css_select("table[data-total]").first["data-total"].to_i
  end

  test "a saved search keeps the list's filters and opens from its link" do
    sign_in
    filters = { "shelters.state" => { type: "equals", filter: "MA" } }.to_json
    get "/conditions/listall", params: { grid_filters: filters }
    assert_select "a#savesearch[href*='grid_filters']"

    get new_search_path, params: { from: "conditions", grid_filters: filters, page: 3 }
    assert_response :success
    query = css_select("input[name=query]").first["value"]
    assert_includes query, "grid_filters"
    assert_not_includes query, "page"

    post post_searches_path, params: { from: "conditions", query: query, selected_action: "new", newname: "MA needs" }
    assert_redirected_to list_searches_path
    search = Search.find_by!(save_name: "MA needs")
    follow_redirect!
    assert_select "a[href*='/conditions/list?preset=#{search.id}']"

    get "/conditions/list", params: { preset: search.id }
    assert_redirected_to "/conditions/list?#{{ grid_filters: filters }.to_query}"
  end

  test "quick start is readable by anyone but only admins can edit it" do
    get "/quick/start"
    assert_response :success
    get "/quick/start/edit"
    assert_response :redirect
    patch "/quick/start", params: { quick_start_edit: "<p>Defaced</p>", commit: "Save" }
    assert_nil SiteSetting.first&.quick_start

    sign_in
    patch "/quick/start", params: { quick_start_edit: "  ", commit: "Save" }
    assert_response :unprocessable_content
    patch "/quick/start", params: { quick_start_edit: "<p>Hurricane guide</p>", commit: "Save" }
    assert_redirected_to "/quick/start"
    follow_redirect!
    assert_select ".quick-start-content", text: /Hurricane guide/
  end

  test "view on map carries the list's state, city, item and type" do
    filters = { "shelters.state" => { operator: "OR", conditions: [ { type: "equals", filter: "MA" }, { type: "equals", filter: "NY" } ] },
                "shelters.town" => { type: "contains", filter: "Boston" },
                "items.name as item_name" => { type: "contains", filter: "water" } }
    get map_path(from_list: 1, grid_filters: filters.to_json, types_submitted: 1, types: { "Animal Shelter" => "1" })
    assert_redirected_to map_path(state: "MA,NY", town: "Boston", item: "water", type: 7)
    follow_redirect!
    assert_select ".map-campaign-filter", text: /MA,NY · Boston · water/
  end

  test "the map filters points by state" do
    ma, ny = shelters(:first_shelter), shelters(:another_shelter)
    ma.update_columns(state: "MA", latitude: 42.3, longitude: -71.0, status: 1, facility_type: 1)
    ny.update_columns(state: "NY", latitude: 40.7, longitude: -74.0, status: 1, facility_type: 1)
    get map_facilities_path(state: "ma")
    ids = response.parsed_body["ids"]
    assert_includes ids, ma.id
    assert_not_includes ids, ny.id
  end

  test "facility type legend filters the list and clears again" do
    get "/facilities/list"
    assert_select ".facility-type-legend a[href*='types']", minimum: 2
    get "/facilities/list", params: { types_submitted: 1, types: { "Shelter" => "1" } }
    assert_select ".facility-type-legend a.is-active", text: /Shelter/
    assert_select ".facility-type-legend a.facility-type-clear"
  end

  test "visitors can't list internal training records by asking for that type" do
    shelters(:first_shelter).update_columns(facility_type: MapController::INTERNAL_TYPE, name: "Training record")
    get "/facilities/list", params: { types: { "Database Training/Admin" => "1" } }
    assert_no_match(/Training record/, response.body)
  end

  test "facility list starts with name, type, country, state, city and last update" do
    get "/facilities/list"
    keys = css_select("table.data-grid thead th[data-filter-key]").map { |th| th["data-filter-key"] }
    assert_equal %w[shelters.name shelters.facility_type shelters.country shelters.state shelters.town shelters.updated_at], keys.first(6)
  end

  test "availability list has an item search box, a map link and hides category at first" do
    get "/conditions/listall"
    assert_select "input#item-search[name=item_search]"
    assert_select "a[data-grid-map][href*='from_list=1']"
    assert_select "th[data-filter-key='categories.name'][data-hidden=true]"
    get "/conditions/list", params: { item_search: "water", avail_need: "Need" }
    target = URI(response.location)
    query = Rack::Utils.parse_nested_query(target.query)
    assert_equal "Need", query["avail_need"]
    assert_equal "water", JSON.parse(query["grid_filters"]).dig("items.name as item_name", "filter")
  end

  test "recent campaigns go by activity, whatever their status" do
    campaign = Campaign.create!(name: "2026 Long Drought", status: "archived", started_on: Date.current)
    campaign.memberships.create!(shelter: shelters(:first_shelter))
    get "/"
    assert_select ".recent-campaigns .campaign-name", text: "2026 Long Drought"
  end

  test "the facilities list links to campaigns in one line instead of listing them" do
    Campaign.create!(name: "2026 Long Drought", status: "active").memberships.create!(shelter: shelters(:first_shelter))
    get "/facilities/list"
    assert_select ".recent-campaigns", count: 0
    assert_select ".service-note a[href='/campaigns']", text: "campaigns"
  end

  test "the add-need form leaves out internal-only items for non-admins" do
    internal = Category.create!(name: "Z - Command & Control (Internal Use ONLY)")
    hidden = Item.create!(name: "Standby Unit Roster")
    hidden.categories << internal
    user = users(:existingbob)
    user.update!(priv_admin: false)
    sign_in("existingbob")
    shelter = shelters(:first_shelter)
    get new_condition_path(type: "Need", shelter: shelter.id, multiple: 1)
    assert_response :success
    assert_no_match(/Standby Unit Roster/, response.body)
    assert_no_difference "Need.count" do
      post conditions_path, params: { type: "Need", shelter: shelter.id, items: { hidden.id.to_s => "1" }, condition: { urgency: 3 } }
    end
  end
end
