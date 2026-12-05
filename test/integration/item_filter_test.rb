require "test_helper"

class ItemFilterTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = Shelter.first
    @category = Category.create!(name: "Filter Meals")
    @parent = item("Filter Meals * (ANY/ALL Types)")
    @hot = item("Filter Meals, Hot Meals")
    @soup = item("Filter Meals, Soup Kitchen")
    @coordination = item("Affiliation: Filter Meals on Wheels")
    [ @parent, @hot, @soup, @coordination ].each { |i| Surplus.create!(shelter: @shelter, item: i, surplus_individual: 3) }
    Surplus.create!(shelter: @shelter, item: @hot, surplus_individual: 1)
  end

  def item(name)
    Item.create!(name: name).tap { |i| @category.items << i }
  end

  def list(extra = {})
    get "/conditions/list", params: { avail_need: "Surplus",
      grid_filters: { "categories.name" => { filterType: "text", type: "equals", filter: "Filter Meals" } }.to_json }.merge(extra)
    assert_response :success
  end

  def total = css_select("table[data-total]").first["data-total"].to_i

  test "compact control lists items with short labels and counts" do
    list
    assert_select ".item-filter-summary", text: /Items:\s*All/
    assert_select ".item-filter-group legend", text: "Filter Meals"
    assert_select ".item-filter-option[title='Filter Meals, Hot Meals'] .item-filter-label", text: "Hot Meals"
    assert_select ".item-filter-option[title='Filter Meals, Hot Meals'] .item-filter-count", text: "(2)"
    assert_select ".item-filter-option[title='Filter Meals * (ANY/ALL Types)'] .item-filter-label", text: "Filter Meals (all types)"
    assert_select "input[aria-label='Filter Meals, Hot Meals (2)']"
    assert_select ".item-filter-button", count: 0
  end

  test "several items can be selected and are shown as removable chips" do
    list("item_ids" => [ @hot.id, @soup.id ])
    assert_equal 3, total
    assert_select ".item-filter-summary", text: /2 selected/
    assert_select ".item-filter-chip", 2
    assert_select ".item-filter-chip[aria-label='Remove Filter Meals, Hot Meals']"
    assert_select "a.item-filter-clear", text: "Clear all"
  end

  test "an ANY/ALL item includes its sub-items" do
    list("item_ids" => [ @parent.id ])
    assert_equal 4, total
  end

  test "comma separated ids work and invalid values are ignored" do
    list("item_ids" => "#{@soup.id},abc,-1,1;DROP")
    assert_equal 1, total
    list("item_ids" => [ "x" ])
    assert_select ".item-filter-chip", 0
  end

  test "coordination items are hidden from visitors" do
    list
    assert_select ".item-filter-option[title^='Affiliation:']", 0
    assert_equal 4, total
  end

  test "coordinators still see coordination items" do
    users(:bob).update_columns(priv_admin: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    list
    assert_select ".item-filter-option[title^='Affiliation:']", 1
    assert_equal 5, total
  end

  test "coordination SQL covers every coordination prefix" do
    Item::COORDINATION_PREFIXES.each { |prefix| assert_includes Item::COORDINATION_IDS_SQL, "ILIKE '#{prefix}%'" }
  end

  test "old single-item grid filter links still work" do
    get "/conditions/list", params: { avail_need: "Surplus", grid_filters: {
      "categories.name" => { filterType: "text", type: "equals", filter: "Filter Meals" },
      "items.name as item_name" => { filterType: "text", type: "equals", filter: "Filter Meals, Soup Kitchen" } }.to_json }
    assert_response :success
    assert_equal 1, total
  end
end
