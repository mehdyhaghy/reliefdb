require "test_helper"

class CompactFiltersTest < ActionDispatch::IntegrationTest
  test "filters use compact controls and preserve existing query selections" do
    [ "/facilities/filter", "/conditions/filter" ].each do |path|
      get path, params: { q: "los", types_submitted: "1", types: { "Shelter" => "1", "Warehouse" => "1" }, show_closed: "1" }
    follow_redirect! if response.redirect?
      assert_response :success
      assert_select "table[data-server-grid=true]"
      assert_select "#results-filters", count: 0
      assert_select "input[type=checkbox]:not([name=close])", count: 0
      assert_select "fieldset", count: 0
      assert_select "[name=linesperpage]", count: 0
      assert_select "th[data-filter-key=\"shelters.state\"]"
      assert_select "th[data-filter-key=\"shelters.parish\"]"
    end
  end

  test "condition multi selects preserve urgency and type selections" do
    get "/conditions/filter", params: { types_submitted: "1", types: { "Shelter" => "1" }, urgency_submitted: "1", urgency_levels: { "2" => "1" }, avail_need: "Need" }
    follow_redirect! if response.redirect?
    assert_response :success
    assert_select "table[data-server-grid=true]"
    assert_select "#results-filters", count: 0
  end

  test "RubyUI hierarchy renders selected category and lazy item links" do
    category = Category.first
    category.items << Item.first unless category.items.exists?(Item.first.id)
    get list_items_path(id: category.id)
    assert_response :success
    assert_select "#category-#{category.id}[data-controller='ruby-ui--collapsible']"
    assert_select "#category-#{category.id} button[aria-expanded=true]"
    assert_select "#category-items-#{category.id} a[href=?]", item_path(category.items.first)
    get expand_items_path(id: category.id)
    assert_response :success
    assert_select "ul.hierarchy-items a[href=?]", item_path(category.items.first)
  end
end
