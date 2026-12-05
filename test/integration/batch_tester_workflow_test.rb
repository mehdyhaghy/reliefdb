require "test_helper"

# A tester made by "Add testers" can add a facility and edit it, but not anyone else's.
class BatchTesterWorkflowTest < ActionDispatch::IntegrationTest
  test "batch tester creates and edits their own facility only" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    post create_batch_admin_users_path, params: { prefix: "fieldtest", count: 1,
                                                  privileges: { priv_read: "1", priv_new_shelters: "1", priv_write: "0", priv_read_sensitive: "0", priv_admin: "0" } }
    login, _name, password = css_select("table.created-accounts tbody tr td").map { |cell| cell.text.strip }
    assert_equal "fieldtest01", login
    reset!

    post login_user_index_path, params: { user: { login:, password: } }
    get root_path
    assert_select ".signed-in-as", text: /Fieldtest/

    get new_shelter_path
    assert_response :success
    assert_difference("Shelter.count", 1) do
      post shelters_path, params: { shelter: { name: "Tester Pantry", town: "Boston", state: "MA", country: "US", facility_type: 2, status: 1 } }
    end
    own = Shelter.order(:id).last
    assert_redirected_to shelter_path(own)
    assert_includes own.users.pluck(:login), login

    get edit_shelter_path(own)
    assert_response :success
    patch shelter_path(own), params: { shelter: { name: "Tester Pantry Renamed" } }
    assert_redirected_to shelter_path(own)
    assert_equal "Tester Pantry Renamed", own.reload.name

    assert_difference("Condition.count", 1) do
      post conditions_path, params: { type: "Need", shelter: own.id, condition: { item_id: Item.first.id, qty_needed: 4, info_source: "Tester" } }
    end

    other = shelters(:another_shelter)
    name = other.name
    get edit_shelter_path(other)
    assert_response :forbidden
    patch shelter_path(other), params: { shelter: { name: "Hijacked" } }
    assert_response :forbidden
    assert_equal name, other.reload.name
    assert_no_difference("Condition.count") do
      post conditions_path, params: { type: "Need", shelter: other.id, condition: { item_id: Item.first.id, qty_needed: 4 } }
    end
  end
end
