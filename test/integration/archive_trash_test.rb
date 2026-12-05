require "test_helper"

# Archive → trash → permanent delete, and the admin "Show archived" lists.
class ArchiveTrashTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = shelters(:first_shelter)
    @item = items(:first_item)
    @user = users(:bob)
  end

  def sign_in(admin: false)
    @user.update!(priv_admin: admin, priv_write: admin)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "admins can list archived facilities, marked, with Show archived" do
    @shelter.archive!(@user)
    sign_in(admin: true)
    get "/facilities/list"
    assert_no_match(/>Test Shelter</, response.body)
    assert_select "a", text: "Show archived"

    get "/facilities/list", params: { show_archived: "1" }
    assert_select "td a[href='#{shelter_path(@shelter)}']", text: "Test Shelter"
    assert_select "td .badge-archived", text: "Archived"
    assert_select "a[aria-pressed=true]", text: "Hide archived"
  end

  test "admins can list archived items, marked, with Show archived" do
    @item.archive!(@user)
    sign_in(admin: true)
    get "/items/list"
    assert_select "td.item-name", text: /\AWater\z/, count: 0
    get "/items/list", params: { show_archived: "1" }
    assert_select "td.item-name", text: /Water\s+Archived/
  end

  test "non-admins never see archived records, even when asking" do
    @shelter.archive!(@user)
    @item.archive!(@user)
    sign_in
    get "/facilities/list", params: { show_archived: "1" }
    assert_no_match(/>Test Shelter</, response.body)
    assert_select "a", text: "Show archived", count: 0
    assert_select ".badge-archived", count: 0
    get "/items/list", params: { show_archived: "1" }
    assert_select ".badge-archived", count: 0
    assert_no_match(/>Water</, response.body)

    get logout_user_index_path
    get "/facilities/list", params: { show_archived: "1" }
    assert_no_match(/>Test Shelter</, response.body)
  end

  test "trashed records are hidden from Show archived too" do
    @shelter.archive!(@user)
    @shelter.trash!(@user)
    @item.archive!(@user)
    @item.trash!(@user)
    sign_in(admin: true)
    get "/facilities/list", params: { show_archived: "1" }
    assert_no_match(/>Test Shelter</, response.body)
    get "/items/list", params: { show_archived: "1" }
    assert_select ".badge-archived", count: 0
    get shelter_path(@shelter)
    assert_response :redirect
  end

  test "Delete in the archive moves to the trash; Restore brings it back" do
    @shelter.archive!(@user)
    sign_in(admin: true)
    assert_no_difference "Shelter.unscoped.count" do
      post admin_archive_trash_path("shelters", @shelter)
    end
    assert_redirected_to admin_archive_path
    follow_redirect!
    deletes_on = I18n.l((Date.current + 30), format: :grid)
    assert_match "moved to trash. Deletes on #{deletes_on}.", response.body
    assert Shelter.trashed.exists?(@shelter.id)
    assert_select "#archived-facilities .count-badge", "0"

    get admin_archive_path(tab: "trash")
    assert_select "td", text: /Test Shelter/
    assert_select "td[data-label='Deletes on']", text: deletes_on
    assert_select "button", text: "Restore"
    assert_select "button", text: "Delete now"

    post admin_archive_restore_path("shelters", @shelter, tab: "trash")
    assert_redirected_to admin_archive_path(tab: "trash")
    assert Shelter.archived.exists?(@shelter.id)
  end

  test "Delete now deletes a trashed item for good; live or archived records cannot be deleted" do
    Need.create!(shelter: @shelter, item: @item, urgency: 1)
    @item.archive!(@user)
    sign_in(admin: true)
    assert_no_difference "Item.unscoped.count" do
      delete admin_archive_destroy_path("items", @item)
    end
    assert_response :not_found

    @item.trash!(@user)
    assert_difference "Item.unscoped.count", -1 do
      delete admin_archive_destroy_path("items", @item, tab: "trash")
    end
    assert_redirected_to admin_archive_path(tab: "trash")
    assert_equal 0, Condition.where(item_id: @item.id).count
  end

  test "non-admins cannot use the archive or trash" do
    @shelter.archive!(@user)
    sign_in
    post admin_archive_trash_path("shelters", @shelter)
    assert_not Shelter.trashed.exists?(@shelter.id)
    @shelter.trash!(@user)
    delete admin_archive_destroy_path("shelters", @shelter)
    assert Shelter.trashed.exists?(@shelter.id)
    get admin_archive_path(tab: "trash")
    assert_no_match(/Test Shelter/, response.body)
  end
end
