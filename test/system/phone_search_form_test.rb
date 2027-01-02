require "application_system_test_case"

# The home page's search form on phones: less used fields are under "More options" (bug bash 261016-04).
class PhoneSearchFormTest < ApplicationSystemTestCase
  setup { current_window.resize_to(390, 844) }
  teardown { current_window.resize_to(1400, 1000) }

  test "phones show search and near, and unfold the other fields" do
    visit "/"
    assert_selector "#map-q"
    assert_selector "#map-place"
    assert_no_selector "#map-type"
    assert_no_selector "#map-country"
    assert_no_selector "input[name=close]"
    click_button "More options"
    assert_selector ".map-more-toggle[aria-expanded=true]"
    assert_selector "#map-type"
    assert_selector "#map-country"
    assert_selector "input[name=close]"
    click_button "More options"
    assert_selector ".map-more-toggle[aria-expanded=false]"
    assert_no_selector "#map-type"
  end

  test "a filter in use is shown, not folded away" do
    type = Shelter::FacilityType.selectable.keys.find { |key| MapController::PRIVATE_TYPES.exclude?(key) }
    visit "/?type=#{type}"
    assert_selector "#map-type"
    visit "/?close=1"
    assert_selector "input[name=close]"
  end

  test "wider windows show every field and no button" do
    current_window.resize_to(768, 900)
    visit "/"
    assert_selector "#map-type"
    assert_selector "#map-country"
    assert_no_selector ".map-more-toggle"
  end
end
