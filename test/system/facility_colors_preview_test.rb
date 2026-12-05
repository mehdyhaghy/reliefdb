require "application_system_test_case"

# Admin › Facility colors and icons: the preview follows the chosen color and icon before saving.
class FacilityColorsPreviewTest < ApplicationSystemTestCase
  test "the preview follows the color and icon" do
    visit "/user/login"
    fill_in "user_login", with: "bob"
    fill_in "user_password", with: "atest"
    find("input[type=submit]").click
    assert_no_current_path "/user/login"
    visit facility_colors_admin_index_path

    row = find("#colors_1").ancestor("tr")
    execute_script(<<~JS, find("#colors_1"))
      arguments[0].value = "#123abc"
      arguments[0].dispatchEvent(new Event("input", { bubbles: true }))
    JS
    assert_equal "rgb(18, 58, 188)", row.find(".facility-color-preview").evaluate_script("this.style.backgroundColor")

    preview = row.find(".facility-color-preview-icon")
    before = preview.evaluate_script("this.innerHTML")
    choice = find("#icons_1").value == "tent" ? "bed" : "tent"
    find("#icons_1").find("option[value=#{choice}]").select_option
    after = preview.evaluate_script("this.innerHTML")
    assert_includes after, "<svg"
    assert_not_equal before, after
  end
end
