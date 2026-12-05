require "test_helper"

# Active filters are shown beside the list count and Clear clears all of them (UI review).
class FilterChipsTest < ActionDispatch::IntegrationTest
  def clear_params
    href = css_select("a#list-clear").first["href"]
    Rack::Utils.parse_query(URI(href).query.to_s)
  end

  test "facility list shows each column filter and the search as removable chips" do
    get "/facilities/list", params: { q: "boston", grid_filters: { "shelters.state" => { filterType: "text", type: "equals", filter: "MA" },
      "shelters.town" => { filterType: "text", operator: "OR", conditions: [ { type: "contains", filter: "Ayer" }, { type: "blank" } ] } }.to_json }
    assert_response :success
    # The count line stays the table's previous sibling and a status region.
    assert_select "p.grid-count[role=status][data-grid-count] + table.data-grid"
    assert_select "p.grid-count [data-grid-count-text]"
    assert_select "p.grid-count [data-grid-chips]" do
      assert_select "button.filter-chip[type=button][data-param=q][aria-label=?]", "Remove filter Search: boston", text: /Search: boston/
      assert_select "button.filter-chip[data-filter-key='shelters.state'][aria-label=?]", "Remove filter State: MA", text: /State: MA/
      assert_select "button.filter-chip[data-filter-key='shelters.town']", text: /City: Ayer or blank/
      assert_select "button[data-clear-all]", text: "Clear all"
    end
  end

  test "facility list without filters has no chips and a hidden Clear link" do
    get "/facilities/list"
    assert_select "[data-grid-chips] button", count: 0
    assert_select "a#list-clear[hidden]"
  end

  test "facility Clear empties the search, campaign and column filters" do
    get "/facilities/list", params: { grid_filters: { "shelters.state" => { type: "equals", filter: "MA" } }.to_json }
    assert_select "a#list-clear:not([hidden])"
    assert_equal({ "q" => "", "grid_filters" => "" }, clear_params)
    assert_equal "/facilities/list", URI(css_select("a#list-clear").first["href"]).path
  end

  test "availability and needs chips use the column headers and Clear keeps only the list type" do
    get "/conditions/list", params: { avail_need: "Surplus", q: "Austin", item_ids: "1",
      grid_filters: { "items.name as item_name" => { filterType: "text", type: "contains", filter: "water" }, "shelters.state" => { type: "notEqual", filter: "TX" } }.to_json }
    assert_response :success
    assert_select "p.grid-count[role=status] + table.data-grid"
    assert_select "[data-grid-chips]" do
      assert_select "button[data-filter-key='items.name as item_name']", text: /Item: water/
      assert_select "button[data-filter-key='shelters.state']", text: /State: not TX/
      assert_select "button[data-param=q]", text: /Search: Austin/
    end
    params = clear_params
    assert_equal "", params["q"]
    assert_equal "", params["grid_filters"]
    assert_equal "Surplus", params["avail_need"]
    assert_nil params["item_ids"]
    assert_nil params["item_search"]
  end

  test "a blank grid_filters address lists everything" do
    get "/facilities/list"
    everything = css_select("table[data-total]").first["data-total"]
    get "/facilities/list", params: { q: "", grid_filters: "" }
    assert_response :success
    assert_select "[data-grid-chips] button", count: 0
    assert_select "table[data-total=?]", everything
  end
end
