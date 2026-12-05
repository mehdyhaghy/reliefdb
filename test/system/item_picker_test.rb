require "application_system_test_case"

class ItemPickerTest < ApplicationSystemTestCase
  setup do
    @shelter = shelters(:first_shelter)
    @item = Item.create!(name: "Pañales para bebé", categories: [ Category.create!(name: "Baby Care") ])
    Item.create!(name: "Baby Formula")
  end

  def sign_in
    visit login_user_index_path
    find('[name="user[login]"]').set("bob")
    find('[name="user[password]"]').set("atest")
    find('input[type="submit"]').click
    assert_current_path "/facilities/list"
  end

  test "a facility manager types part of an item name, picks it and adds a need" do
    sign_in
    visit new_condition_path(shelter: @shelter.id, type: "Need")
    assert_selector "select#condition_item_id", visible: :hidden
    combobox = find("input[role=combobox]")
    assert_equal combobox[:id], find("label", text: "Choose an existing item *")[:for]

    combobox.send_keys("BEBE")
    assert_equal "true", combobox["aria-expanded"]
    within("[role=listbox]") do
      assert_selector "[role=option]", count: 1
      assert_selector "[role=option][aria-selected=true]", text: "Pañales para bebé"
      assert_selector ".item-picker-category", text: "Baby Care"
    end
    assert_equal find("[role=option]", text: "Pañales para bebé")[:id], combobox["aria-activedescendant"]

    combobox.send_keys("zzz")
    assert_text "No items match."
    combobox.send_keys(*([ :backspace ] * 7), "b")
    assert_selector "[role=option]", count: 2
    combobox.send_keys(:down, :up, :escape)
    assert_selector "[role=listbox]", visible: :hidden
    combobox.send_keys(:down)
    find("[role=option]", text: "Pañales para bebé").click
    assert_equal "Pañales para bebé", combobox.value
    assert_equal @item.id.to_s, find("select#condition_item_id", visible: :hidden).value

    fill_in "condition_qty_needed", with: "8"
    fill_in "condition_info_source", with: "Phone call"
    assert_difference("Need.count", 1) do
      click_button "Create need"
      assert_current_path shelter_path(@shelter)
    end
    need = Need.order(:id).last
    assert_equal @item, need.item
    assert_equal 8, need.qty_needed
  end

  test "Enter picks the highlighted match without submitting the form" do
    sign_in
    visit new_condition_path(shelter: @shelter.id, type: "Surplus")
    combobox = find("input[role=combobox]")
    combobox.send_keys("formula", :enter)
    assert_equal "Baby Formula", combobox.value
    assert_current_path(/conditions\/new/)
    assert_equal Item.find_by(name: "Baby Formula").id.to_s, find("select#condition_item_id", visible: :hidden).value
  end

  test "each typed word is matched on its own, in any order (bug bash 261124-001)" do
    sign_in
    visit new_condition_path(shelter: @shelter.id, type: "Surplus")
    combobox = find("input[role=combobox]")
    combobox.send_keys("formula baby")
    within("[role=listbox]") { assert_selector "[role=option]", count: 1, text: "Baby Formula" }

    visit new_condition_path(shelter: @shelter.id, type: "Surplus", multiple: 1)
    filter = find("#item-checklist-filter")
    filter.send_keys("bebe pañales")
    assert_selector "label.choice-label", text: "Pañales para bebé"
    assert_no_selector "label.choice-label", text: "Baby Formula"
    filter.send_keys(:enter)
    assert find("label.choice-label", text: "Pañales para bebé").find("input[type=checkbox]").checked?
  end
end
