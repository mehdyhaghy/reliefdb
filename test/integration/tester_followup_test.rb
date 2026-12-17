require "test_helper"

# Changes from the second round of October 2026 test-environment feedback.
class TesterFollowupTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = shelters(:first_shelter)
    @user = users(:bob)
  end

  def sign_in(admin: false)
    @user.update!(priv_admin: admin)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "home page is the facility map with recent campaigns" do
    get "/"
    assert_response :success
    assert_select "h1.visually-hidden", "Facility map"
    assert_select ".facility-map"
  end

  test "change history and updated-by show the first name, not the full name" do
    sign_in
    patch shelter_path(@shelter), params: { shelter: { notes: "Changed for the history test" } }
    get shelter_path(@shelter)
    assert_select ".history-meta", text: /Bob/
    assert_select ".history", text: /Bob Test/, count: 0
  end

  test "new facility requires country and a state in the US, marked in red; city is optional" do
    sign_in
    get new_shelter_path
    assert_select "label[for=shelter_town] .required", count: 0
    assert_select "label[for=shelter_country] .required", "(required)"
    assert_select "label[for=shelter_state] .required", "(required in the US)"
    assert_select "select[name='shelter[country]'] option[selected][value=US]"

    assert_no_difference "Shelter.count" do
      post shelters_path, params: { shelter: { name: "No place yet", country: "US" } }
    end
    assert_select "#error_explanation li", text: /City/, count: 0
    assert_select "#error_explanation li", text: /State/

    assert_difference "Shelter.count", 1 do
      post shelters_path, params: { shelter: { name: "Port-au-Prince clinic", town: "Port-au-Prince", country: "HT" } }
    end
    assert_equal "HT", Shelter.order(:id).last.country
  end

  test "existing facilities without a town can still be edited" do
    sign_in
    @shelter.update_columns(town: nil, state: nil, country: nil)
    patch shelter_path(@shelter), params: { shelter: { notes: "Still editable" } }
    assert_equal "Still editable", @shelter.reload.notes
  end

  test "avails/needs grid starts with country, state, town, name, item, needed, available, last update, then website and phone (bug bash 261204-001, 261209-001)" do
    get "/conditions/listall"
    keys = css_select("table.data-grid thead th[data-filter-key]").map { |th| th["data-filter-key"] }
    assert_equal [ "shelters.country", "shelters.state", "shelters.town", "shelters.name as shelter_name", "items.name as item_name",
                   "conditions.qty_needed", "conditions.surplus_individual", "conditions.updated_at", "shelters.website", "shelters.main_phone" ], keys.first(10)
  end

  test "facility grid has a country column" do
    @shelter.update_columns(country: "US")
    get "/facilities/list"
    assert_select "th[data-filter-key='shelters.country']", text: /Country/
  end

  test "archiving a facility hides it until an admin brings it back online" do
    Need.create!(shelter: @shelter, item: Item.first, urgency: 1)
    sign_in(admin: true)
    delete shelter_path(@shelter)
    assert Shelter.unscoped.find(@shelter.id).archived?

    assert_not Shelter.exists?(@shelter.id)
    get "/facilities/list"
    assert_no_match(/>Test Shelter</, response.body)
    get "/conditions/listall"
    assert_no_match(/Test Shelter</, response.body)
    get shelter_path(@shelter)
    assert_select ".archived-banner", /Archived/
    assert_select "a", text: /Edit facility/, count: 0

    get admin_archive_path
    assert_select "td a[href='#{shelter_path(@shelter)}']", text: /Test Shelter/
    get admin_archive_path(q: "test shel")
    assert_select "td", text: /Test Shelter/
    get admin_archive_path(q: "no such facility")
    assert_select ".empty-state", /No archived facilities match/
    post admin_archive_bring_online_path("shelters", @shelter)
    assert Shelter.exists?(@shelter.id)
  end

  test "archiving an item hides it and its needs until an admin brings it back online" do
    item = Item.first
    Need.create!(shelter: @shelter, item: item, urgency: 1)
    sign_in(admin: true)
    delete item_path(item)
    assert Item.unscoped.find(item.id).archived?
    assert_not Item.exists?(item.id)
    get "/conditions/listall"
    assert_no_match(/>#{Regexp.escape(item.name)}</, response.body)
    get shelter_path(@shelter)
    assert_response :success

    get admin_archive_path
    assert_select "td", text: /#{Regexp.escape(item.name)}/
    post admin_archive_bring_online_path("items", item)
    assert Item.exists?(item.id)
  end

  test "an admin can delete a trashed facility for good" do
    Need.create!(shelter: @shelter, item: Item.first, urgency: 1)
    @shelter.archive!(@user)
    @shelter.trash!(@user)
    sign_in(admin: true)
    conditions = Condition.where(shelter_id: @shelter.id).count
    assert_difference "Shelter.unscoped.count", -1 do
      assert_difference "Condition.count", -conditions do
        delete admin_archive_destroy_path("shelters", @shelter)
      end
    end
  end

  test "an admin can delete a trashed item for good" do
    item = Item.first
    item.archive!(@user)
    item.trash!(@user)
    sign_in(admin: true)
    assert_difference "Item.unscoped.count", -1 do
      delete admin_archive_destroy_path("items", item)
    end
    assert_equal 0, Condition.where(item_id: item.id).count
  end

  test "the archive pages long lists and keeps the page after bringing one back" do
    stub_const(Admin::ArchiveController, :PER_PAGE, 2) do
      shelters = 5.times.map { |n| Shelter.create!(name: "Archived #{n}", town: "Town", country: "HT").tap { |shelter| shelter.archive!(@user) } }
      sign_in(admin: true)
      get admin_archive_path(facility_page: 2)
      assert_select "nav[aria-label='Archived facility pages']", text: /Page 2 of 3/
      assert_select "#archived-facilities .count-badge", "5"
      assert_select "td", text: /Archived 2/
      post admin_archive_bring_online_path("shelters", shelters[2], facility_page: 2)
      assert_redirected_to admin_archive_path(facility_page: 2)
    end
  end

  test "admin campaigns are listed a page at a time" do
    stub_const(Admin::CampaignsController, :PER_PAGE, 1) do
      2.times { |n| Campaign.create!(name: "Paged campaign #{n}", status: "active") }
      sign_in(admin: true)
      get admin_campaigns_path(page: 2)
      assert_select "nav[aria-label='Campaign pages'] span", /Page 2 of #{Campaign.count}/
      assert_select "table.admin-table tbody tr", 1
    end
  end

  def stub_const(klass, name, value)
    original = klass.const_get(name)
    klass.send(:remove_const, name)
    klass.const_set(name, value)
    yield
  ensure
    klass.send(:remove_const, name)
    klass.const_set(name, original)
  end

  test "archived facilities stay hidden from non-admins" do
    @shelter.archive!(@user)
    sign_in
    get shelter_path(@shelter)
    assert_response :redirect
  end

  test "admin pages share one back link and retired facility types are not offered colors" do
    sign_in(admin: true)
    [ admin_users_path, edit_admin_settings_path, facility_colors_admin_index_path, admin_backups_path ].each do |path|
      get path
      assert_select "nav.breadcrumb a[href='#{list_admin_index_path}']", { text: "← Administration" }, path
    end
    get facility_colors_admin_index_path
    assert_select "td", text: "Unassigned Region/Area", count: 0
    get admin_campaigns_path
    assert_select "#header a[aria-current=page]", count: 0
  end

  test "archiving is for admins only" do
    sign_in
    get admin_archive_path
    assert_response :forbidden
    delete shelter_path(@shelter)
    assert Shelter.exists?(@shelter.id)
    item = Item.first
    delete item_path(item)
    assert Item.exists?(item.id)
    get edit_shelter_path(@shelter)
    assert_select "form.delete-record", count: 0
  end

  test "a blank website is not shown as http://" do
    [ "", "  ", "http://" ].each do |blank|
      @shelter.update_columns(website: blank)
      assert_nil @shelter.reload.website, blank.inspect
      get shelter_path(@shelter)
      assert_select "a[href^='http:']", count: 0
    end
    @shelter.update_columns(website: "example.org/help")
    assert_equal "http://example.org/help", @shelter.reload.website
  end
end
