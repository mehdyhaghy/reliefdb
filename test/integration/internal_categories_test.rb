require "test_helper"

class InternalCategoriesTest < ActionDispatch::IntegrationTest
  setup do
    @internal = Category.create!(name: "Z - Command & Control (Internal Use ONLY)")
    @public = Category.create!(name: "Public Help Services")
    @internal_item = Item.create!(name: "Standby Unit Roster")
    @internal_item.categories << @internal
    @shared_item = Item.create!(name: "Shared Hotline Info")
    @shared_item.categories << [ @internal, @public ]
    @shelter = Shelter.order(:id).first
    @shelter.update_columns(latitude: 30.31, longitude: -89.33, status: 1, facility_type: 1)
    Surplus.create!(shelter: @shelter, item: @internal_item, surplus_individual: 1)
    Surplus.create!(shelter: @shelter, item: @shared_item, surplus_individual: 1)
  end

  test "scopes separate internal categories and internal-only items" do
    assert_includes Category.internal, @internal
    assert_not_includes Category.public_only, @internal
    assert_includes Item.internal_only, @internal_item
    assert_not_includes Item.internal_only, @shared_item
    assert_equal [ "Public Help Services" ], @shared_item.visible_categories(nil).map(&:name)
    assert_equal 2, @shared_item.visible_categories(users(:bob)).size
  end

  test "visitors do not see internal categories in item lists or category pages" do
    get "/items/list"
    assert_no_match(/Internal Use ONLY/i, response.body)
    get "/items/list", params: { alphabetical: 1 }
    assert_no_match(/Internal Use ONLY|Standby Unit Roster/i, response.body)
    assert_match(/Shared Hotline Info/, response.body)
    get "/categories/#{@internal.id}"
    assert_response :not_found
  end

  test "availability grid hides internal-only items and internal category names" do
    get "/conditions/listall", params: { linesperpage: 500 }
    assert_no_match(/Standby Unit Roster|Internal Use ONLY/i, response.body)
    assert_match(/Shared Hotline Info/, response.body)
  end

  test "map search does not match internal-only items for visitors" do
    get "/map/facilities", params: { q: "Standby Unit" }
    assert_not_includes response.parsed_body["ids"], @shelter.id
    get "/map/facilities", params: { q: "Shared Hotline" }
    assert_includes response.parsed_body["ids"], @shelter.id
  end

  test "resource guide services exclude internal-only items" do
    data = ResourceGuidePdf.new(Shelter.where(id: @shelter.id)).payload([ @shelter ], 1)
    services = data[:states].first[:facilities].first[:services]
    assert_includes services, "Shared Hotline Info"
    assert_not_includes services, "Standby Unit Roster"
  end

  test "admins still see internal categories" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/items/list", params: { alphabetical: 1 }
    assert_match(/Standby Unit Roster/, response.body)
    assert_match(/Internal Use ONLY/i, response.body)
  end
end
