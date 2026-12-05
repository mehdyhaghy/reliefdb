require "test_helper"

class DisasterUsabilityTest < ActionDispatch::IntegrationTest
  test "facility pagination searches beyond the first page and keeps sorting filters" do
    25.times { |i| Shelter.create!(name: "Paging #{i}", town: "Austin", state: "TX", country: "US", parish: "Travis", facility_type: 1, status: 1) }
    get "/facilities/list", params: { state: "TX", linesperpage: 20 }
    assert_response :success
    assert_select "table.server-results tbody tr", count: 20
    assert_select "a[rel=next]", minimum: 1
    assert_select "nav.results-navigation", text: /27 results/, minimum: 1
    get "/facilities/list", params: { q: "Test Shelter Two" }
    assert_select "table.server-results tbody tr", count: 1
    assert_select "a", text: "Test Shelter Two"
    get "/facilities/list", params: { page: 2, linesperpage: 20, state: "TX" }
    assert_select "table.server-results tbody tr", count: 7
  end

  test "facility filters exclude closed regional and other county records" do
    shelters(:another_shelter).update_columns(status: 3, parish: "Other", facility_type: 5)
    [ { county: "Travis" }, { show_closed: "0" }, { show_regional: "0" },
      { types_submitted: "1", types: { "Shelter" => "1" } } ].each do |filters|
      get "/facilities/list", params: filters
      assert_response :success
      assert_select "table.server-results tbody tr", count: 1
      assert_select "table.server-results", text: /Test Shelter/
    end
    get "/facilities/list", params: { types_submitted: "1" }
    assert_select "table.server-results tbody tr", count: 0
    assert_select "nav", text: /No results found/, minimum: 1
  end

  test "unchecked facility form values survive redirect" do
    get "/facilities/filter"
    follow_redirect! if response.redirect?
    assert_response :success
    assert_select "#results-filters", count: 0
    assert_select "input[name=adv_search]", count: 0
    assert_select "th[data-filter-key=\"shelters.state\"]"
    assert_select "th[data-filter-key=\"shelters.parish\"]"
  end

  test "invalid pagination and facility sort are harmless" do
    get "/facilities/list", params: { page: -2, linesperpage: 0, sort: "garbage DESC" }
    assert_response :success
    get "/conditions/list", params: { page: -2, linesperpage: 0 }
    assert_response :success
    assert_select "table.server-results"
  end

  test "facility phone is actionable and editing is not described as verification" do
    shelters(:first_shelter).update_columns(main_phone: "512-555-0100")
    get "/facilities/list"
    assert_select "a[href='tel:5125550100']"
    get shelter_path(shelters(:first_shelter))
    assert_select "a[href='tel:5125550100']"
    assert_includes response.body, "not confirmation of current availability"
  end

  test "administrator contact page renders without obsolete permission controls" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/about/contact"
    assert_response :success
    assert_select "input[type=checkbox]", count: 0
  end

  test "quick links resolve categories by name instead of historical ids" do
    categories(:another_category).update!(name: "Housing")
    get "/facilities/list"
    assert_select ".quick-find a", text: "Housing" do |links|
      assert_includes links.first["href"], "grid_filters="
      assert_includes links.first["href"], "Housing"
      assert_includes links.first["href"], "avail_need=Surplus"
    end
  end
end
