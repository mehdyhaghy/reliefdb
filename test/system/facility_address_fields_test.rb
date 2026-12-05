require "application_system_test_case"

# The facility form asks for a US state only for US facilities; elsewhere Region / Province.
class FacilityAddressFieldsTest < ApplicationSystemTestCase
  def sign_in
    visit login_user_index_path
    find('[name="user[login]"]').set("bob")
    find('[name="user[password]"]').set("atest")
    find('input[type="submit"]').click
    assert_current_path "/facilities/list"
  end

  test "the state field follows the country" do
    sign_in
    visit new_shelter_path
    assert_selector "#shelter_state", visible: true
    find("#shelter_country").select("Haiti")
    assert_no_selector "#shelter_state", visible: true
    assert_selector "#shelter_region", visible: true
    find("#shelter_country").find("option[value=US]").select_option
    assert_selector "#shelter_state", visible: true
  end
end
