require "test_helper"

class RenameItemTest < ActionDispatch::IntegrationTest
  test "editors can rename an item from a record and come back to it (bug bash 261017-010)" do
    item = Item.create!(name: "Comfort Kits")
    condition = Surplus.create!(shelter: shelters(:first_shelter), item:)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }

    get edit_condition_path(condition)
    link = css_select("a.rename-item").first
    assert link, "rename link on the record"
    assert_select "a.see-item[href=?]", "/conditions/list?item=#{item.id}"
    get link["href"]
    assert_response :success
    patch item_path(item), params: { item: { name: "Comfort/Emergency Kits" } }
    assert_redirected_to edit_condition_path(condition)
    assert_equal "Comfort/Emergency Kits", item.reload.name

    get "/conditions/list", params: { grid_filters: { "items.name as item_name" => { filterType: "text", type: "equals", filter: item.name } }.to_json }
    assert_select ".list-filter-note a.rename-item"
  end

  test "visitors do not see it" do
    item = Item.create!(name: "Comfort Kits")
    get "/conditions/list", params: { grid_filters: { "items.name as item_name" => { filterType: "text", type: "equals", filter: item.name } }.to_json }
    assert_select "a.rename-item", count: 0
  end
end
