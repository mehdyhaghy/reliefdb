require "test_helper"

class GridColumnFiltersTest < ActionDispatch::IntegrationTest
  test "facility column filters query the complete dataset and use labels" do
    shelter = Shelter.first
    shelter.update_columns(name: "Unique grid facility", status: 1)
    get "/facilities/list", params: { grid_filters: { "shelters.name" => { type: "contains", filter: "Unique grid" }, "shelters.status" => { type: "equals", filter: "Open" } }.to_json }
    assert_response :success
    assert_select "table[data-total='1']"
    assert_select "tbody", text: /Unique grid facility/
    assert_select "#results-filters", count: 0
    assert_select "th[data-filter-key='shelters.state']"
    get "/facilities/list", params: { grid_filters: { "shelters.name" => { type: "equals", filter: "' OR 1=1 --" } }.to_json }
    assert_select "table[data-total='0']"
  end

  test "condition numeric filters combine before counting and pagination" do
    get "/conditions/list", params: { grid_filters: { "conditions.qty_needed" => { type: "greaterThan", filter: 99999999 } }.to_json }
    assert_response :success
    assert_select "table[data-total='0']"
    assert_select "#results-filters", count: 0
  end

  test "parser ignores unknown columns and handles compound predicates safely" do
    assert_empty GridFilters.clauses('{"bad SQL":{"type":"equals","filter":"a"}}', Facility.cols)
    assert_empty GridFilters.clauses("invalid", Facility.cols)
    clauses = GridFilters.clauses({ "shelters.state" => { operator: "OR", conditions: [ { type: "equals", filter: "TX" }, { type: "equals", filter: "LA" } ] } }.to_json, Facility.cols)
    assert_equal [ "TX", "LA" ], clauses.first.drop(1)
    assert_includes clauses.first.first, " OR "
  end
  test "category links become column filters without a separate item directory" do
    condition = Condition.first
    category = Category.create!(name: "Grid Services")
    category.items << condition.item
    other = Category.create!(name: "Grid Housing")
    other.items << condition.item
    get "/conditions/list", params: { category: category.id }
    assert_response :redirect
    assert_includes response.location, "grid_filters"
    follow_redirect!
    assert_response :success
    assert_select "#listnotes", count: 0
    assert_select "th[data-filter-key='categories.name']"
    assert_select "tbody", text: /Grid Services/
    assert_select "tbody", text: /Grid Housing/
    assert_select "tbody a[href=?]", item_path(condition.item), count: 0
    assert_equal Condition.where(item_id: condition.item_id).count, css_select("table[data-total]").first["data-total"].to_i
  end
end
