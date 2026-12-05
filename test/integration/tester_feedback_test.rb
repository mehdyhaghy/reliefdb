require "test_helper"

# Changes from the October 2026 test-environment feedback.
class TesterFeedbackTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = shelters(:first_shelter)
    @user = users(:bob)
  end

  def sign_in_as_admin
    @user.update!(priv_admin: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "several needs at once shows a checklist and creates one need per item plus new items" do
    sign_in_as_admin
    get new_condition_path(type: "Need", shelter: @shelter.id, multiple: 1)
    assert_response :success
    assert_select "h1", "List Several New Needs"
    assert_select "legend", "Choose existing items *"
    assert_select "input[type=checkbox][name^='items[']", minimum: 2
    assert_select "select[name='condition[item_id]']", count: 0

    Category.find_or_create_by!(name: "New/Unassigned") # present in production data
    picked = Item.order(:id).first(2)
    assert_difference [ "Need.count" ], 3 do
      post conditions_path, params: { type: "Need", shelter: @shelter.id, multiple: 1,
                                      items: picked.to_h { |item| [ item.id.to_s, "1" ] },
                                      new_items: "Brand new widget\nx", condition: { urgency: 3, info_source: "Feedback test" } }
    end
    assert_redirected_to shelter_path(@shelter)
    created = Item.find_by!(name: "Brand new widget")
    assert_equal [ "New/Unassigned" ], created.categories.map(&:name)
  end

  test "single need form uses the clearer labels" do
    sign_in_as_admin
    get new_condition_path(type: "Need", shelter: @shelter.id)
    assert_select "h1", "Add a need"
    assert_select "label", "Choose an existing item *"
  end

  test "availability/needs table starts with country, state and town" do
    get "/conditions/listall"
    headers = css_select("table[data-server-grid=true] thead th").map { |th| th.text.squish }
    assert_equal [ "Country", "State", "City" ], headers.first(3)
  end

  test "resource guide no longer carries the old Katrina credits" do
    assert_not ResourceGuidePdf.new(Shelter.all).payload([], 0).key?(:credits)
    assert_no_match(/Katrina/, File.read(ResourceGuidePdf::TEMPLATE))
  end

  test "facility list no longer shows the Find facilities heading" do
    get "/facilities/list"
    assert_select "h1", text: "Find facilities", count: 0
    assert_select ".page-heading h1", "Facilities/Organizations"
  end
end
