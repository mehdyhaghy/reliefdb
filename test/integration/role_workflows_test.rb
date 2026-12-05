require "test_helper"

class RoleWorkflowsTest < ActionDispatch::IntegrationTest
  setup do
    @owned = shelters(:first_shelter)
    @other = shelters(:another_shelter)
    Need.create!(shelter: @other, item: Item.first, qty_needed: 5, urgency: 3)
    @user = users(:bob)
  end

  def sign_in_as(role)
    @user.update!(priv_admin: role == :admin, priv_write: false, priv_new_shelters: false)
    @user.shelters = role == :owner ? [ @owned ] : []
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "admin can create and edit needs and availability for either facility" do
    sign_in_as(:admin)
    [ @owned, @other ].each { |shelter| assert_condition_workflow(shelter) }
  end

  test "owner can create and edit own records but cannot write another facility" do
    sign_in_as(:owner)
    assert_condition_workflow(@owned)
    assert_writes_denied(@other)
    get shelter_path(@other)
    assert_no_management_links
    get edit_condition_path(@owned.conditions.first)
    assert_response :success
    assert_select "button", text: "Delete item for this facility", count: 0
  end

  test "reader sees no management controls and cannot write either facility" do
    sign_in_as(:reader)
    [ @owned, @other ].each do |shelter|
      get shelter_path(shelter)
      assert_response :success
      assert_no_management_links
      assert_writes_denied(shelter)
    end
  end

  private

  def assert_condition_workflow(shelter)
    { "Need" => :qty_needed, "Surplus" => :surplus_individual }.each do |type, field|
      assert_difference("Condition.count", 1) do
        post conditions_path, params: { type: type, shelter: shelter.id, condition: { item_id: Item.first.id, field => 12, info_source: "Role test" } }
      end
      assert_redirected_to shelter_path(shelter)
      condition = Condition.order(:id).last
      get edit_condition_path(condition), params: { return_to_shelter: "1" }
      assert_response :success
      assert_select "a[href=?]", shelter_path(shelter), text: "Cancel"
      patch condition_path(condition), params: { return_to_shelter: "1", type.downcase => { field => 17, shelter_id: @other.id } }
      assert_redirected_to shelter_path(shelter)
      assert_equal 17, condition.reload[field]
      assert_equal shelter.id, condition.shelter_id
    end
  end

  def assert_writes_denied(shelter)
    %w[Need Surplus].each do |type|
      assert_no_difference("Condition.count") do
        post conditions_path, params: { type: type, shelter: shelter.id, condition: { item_id: Item.first.id, qty_needed: 99, surplus_individual: 99 } }
      end
      assert_response :forbidden
    end
    condition = shelter.conditions.first
    before = condition.attributes
    patch condition_path(condition), params: { condition: { qty_needed: 99, surplus_individual: 99 } }
    assert_response :forbidden
    assert_equal before, condition.reload.attributes
  end

  def assert_no_management_links
    assert_select "a[href*='/conditions/new']", count: 0
    assert_select "a[href*='quickedit']", count: 0
    assert_select "a[href=?]", new_shelter_path, count: 0
    assert_select "a[aria-label='Edit condition']", count: 0
  end
end
