require "test_helper"

# Items link to every facility listing them (bug bash 261116-003, 04, 05).
class ItemLinksTest < ActionDispatch::IntegrationTest
  test "a facility's needs and available items link to everyone with that item on the same side" do
    shelter = shelters(:first_shelter)
    get shelter_path(shelter)
    assert_select "a[href=?]", list_conditions_path(item: 1, avail_need: "Need"), text: "All who need this"
    assert_select "a[href=?]", list_conditions_path(item: 1, avail_need: "Surplus"), text: "All who have this"
  end

  test "item names on the needs and available list link to a short address that lists everyone with that item" do
    get listall_conditions_path
    assert_select "td a[href=?]", list_conditions_path(item: 1)
    get list_conditions_path(avail_need: "Need")
    assert_select "td a[href=?]", list_conditions_path(item: 1, avail_need: "Need")
    get list_conditions_path(item: 1, avail_need: "Need")
    assert_redirected_to(/grid_filters=/)
    assert_match "avail_need=Need", response.location
    follow_redirect!
    assert_response :success
    assert_select "td a[href=?]", list_conditions_path(item: 1, avail_need: "Need")
  end
end
