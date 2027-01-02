require "test_helper"

# The item field on need/availability forms: a plain select (works without JavaScript)
# that the item-picker controller turns into a searchable combobox.
class ItemPickerTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = shelters(:first_shelter)
    @internal = Category.create!(name: "Z - Command & Control (Internal Use ONLY)")
    @public = Category.create!(name: "Público Help")
    @internal_item = Item.create!(name: "Standby Unit Roster", categories: [ @internal ])
    @shared_item = Item.create!(name: "Shared Hotline Info", categories: [ @internal, @public ])
    @archived_item = Item.create!(name: "Retired Blankets")
    @archived_item.archive!(users(:bob))
  end

  def sign_in(admin:)
    users(:bob).update!(priv_admin: admin, priv_write: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  def option_names
    css_select("select#condition_item_id option").map(&:text)
  end

  test "new need form keeps the item select as the picker's fallback" do
    sign_in(admin: false)
    get new_condition_path, params: { shelter: @shelter.id, type: "Need" }
    assert_response :success
    assert_select "[data-controller='item-picker'][data-item-picker-placeholder-value][data-item-picker-no-match-value]" do
      assert_select "label[for='condition_item_id']", text: "Choose an existing item *"
      assert_select "select#condition_item_id[name='condition[item_id]'][data-item-picker-target='select']"
    end
    assert_equal "Select item...", option_names.first
    assert_includes option_names, "Water"
    assert_select "option[value='#{@shared_item.id}'][data-category='Público Help']"
  end

  test "writers are not offered archived or internal-only items" do
    sign_in(admin: false)
    get new_condition_path, params: { shelter: @shelter.id, type: "Surplus" }
    assert_includes option_names, @shared_item.name
    assert_not_includes option_names, @internal_item.name
    assert_not_includes option_names, @archived_item.name
    assert_no_match(/Internal Use ONLY/i, response.body)
  end

  test "admins are offered internal items with their internal category" do
    sign_in(admin: true)
    get new_condition_path, params: { shelter: @shelter.id, type: "Need" }
    assert_includes option_names, @internal_item.name
    assert_not_includes option_names, @archived_item.name
    assert_select "option[value='#{@shared_item.id}'][data-category=?]", "Público Help, Z - Command & Control (Internal Use ONLY)"
  end

  test "edit form uses the picker with the current item chosen" do
    sign_in(admin: false)
    need = Need.create!(shelter: @shelter, item: items(:another_item), qty_needed: 3, urgency: 3)
    get edit_condition_path(need)
    assert_response :success
    assert_select "[data-controller='item-picker'] select[data-item-picker-target='select'] option[selected][value='#{items(:another_item).id}']"
  end

  test "several-at-once form keeps its filtered checklist without the picker" do
    sign_in(admin: false)
    get new_condition_path, params: { shelter: @shelter.id, type: "Need", multiple: 1 }
    assert_select "[data-controller='item-picker']", count: 0
    assert_select "fieldset[data-controller~='checklist-filter'] input[name='items[#{@shared_item.id}]']"
    assert_select "input[name='items[#{@internal_item.id}]']", count: 0
    assert_select "input[name='items[#{@archived_item.id}]']", count: 0
    # Folded groups by category (bug bash 261011-51): only what the editor may see, each item sent once.
    groups = JSON.parse(css_select("[data-category-groups-groups-value]").first["data-category-groups-groups-value"])
    assert_includes groups.to_h["Público Help"], @shared_item.id
    assert_not_includes groups.map(&:first).join, "Internal Use ONLY"
    assert_select "input[name='items[#{@shared_item.id}]']", count: 1
    assert_equal "Other items", groups.last.first
    assert_equal css_select("input[name^='items[']").map { |box| box["id"].delete_prefix("items_").to_i }.sort, groups.flat_map(&:last).uniq.sort
  end

  test "the picked item id submits as before; hidden items cannot be submitted" do
    sign_in(admin: false)
    assert_difference("Need.count", 1) do
      post conditions_path, params: { type: "Need", shelter: @shelter.id, condition: { item_id: @shared_item.id, qty_needed: 4, info_source: "Picker test" } }
    end
    assert_redirected_to shelter_path(@shelter)
    assert_equal @shared_item, Need.order(:id).last.item
    [ @internal_item, @archived_item ].each do |item|
      assert_no_difference("Condition.count") do
        post conditions_path, params: { type: "Need", shelter: @shelter.id, condition: { item_id: item.id, qty_needed: 4, info_source: "Picker test" } }
      end
    end
  end
end
