require "test_helper"

class UiPatternsTest < ActionDispatch::IntegrationTest
  setup do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "list edit actions render self contained icons" do
    [ "/conditions/listall", "/facilities/list", "/categories/list" ].each do |path|
      get path
    follow_redirect! if response.redirect?
      assert_response :success
      assert_select "a[aria-label^='Edit '] svg path", minimum: 1
      assert_select "i.fa-edit", count: 0
    end
  end

  test "need forms preserve stored enum selections and edits" do
    need = Need.first
    need.update_columns(urgency: 3, can_buy_local: 2)
    get edit_condition_path(need)
    assert_response :success
    assert_select "select[name='need[urgency]'] option[selected][value='3']"
    assert_select "select[name='need[can_buy_local]']", count: 0
    patch condition_path(need), params: { need: { urgency: 4 } }
    assert_response :redirect
    assert_equal 4, need.reload[:urgency]
    assert_equal 2, need[:can_buy_local]
  end

  test "filter controls have unique identifiers and matching labels" do
    [ "/facilities/filter", "/conditions/filter" ].each do |path|
      get path
    follow_redirect! if response.redirect?
      assert_response :success
      ids = css_select("[id]").map { |e| e["id"] }
      assert_equal ids.uniq, ids
      assert_select "th[data-filter-key=\"shelters.parish\"]", count: 1
    end
  end

  test "bulk edit loads enum values and accepts changes" do
    need = Need.first
    need.update_columns(urgency: 3, can_buy_local: 2)
    get "/shelters/quickedit", params: { id: need.shelter_id }
    assert_response :success
    assert_select "select[name='conditions[#{need.id}][urgency]'] option[selected][value='3']"
    assert_select "select[name='conditions[#{need.id}][can_buy_local]']", count: 0
    patch quickupdate_shelter_path(need.shelter), params: { conditions: { need.id.to_s => { qty_needed: 42, urgency: 4 } } }
    assert_response :redirect
    assert_equal 42, need.reload.qty_needed
    assert_equal 4, need[:urgency]
    assert_equal 2, need[:can_buy_local]
  end

  test "simplified facility and item forms preserve uncommon stored details" do
    shelter = shelters(:first_shelter)
    shelter.update_columns(forklift: 2, pallet_jack: 2, fee_amount: 25, planned_enddate: Date.new(2027, 1, 1))
    get edit_shelter_path(shelter)
    assert_response :success
    %w[forklift pallet_jack loading_dock dc_population dc_shelters dc_more waiting_list waiting_list_explanation fee_amount fee_is_for fee_explanation payment_forms clients_must_bring planned_enddate temp_perm_explanation].each do |field|
      assert_select "[name='shelter[#{field}]']", count: 0
    end
    assert_select "textarea[name='shelter[notes]']"
    patch shelter_path(shelter), params: { shelter: { notes: "Call before delivery" } }
    assert_response :redirect
    shelter.reload
    assert_equal 2, shelter[:forklift]
    assert_equal 2, shelter[:pallet_jack]
    assert_equal 25, shelter.fee_amount
    assert_equal Date.new(2027, 1, 1), shelter.planned_enddate
    item = Item.first
    item.update_columns(qty_per_pallet: 48)
    get edit_item_path(item)
    assert_select "[name='item[qty_per_pallet]']", count: 0
    patch item_path(item), params: { item: { notes: "Pack securely" } }
    assert_response :redirect
    assert_equal 48, item.reload.qty_per_pallet
  end

  test "quick start volunteer and saved search screens render" do
    [ "/quick/start", "/quick/volunteer/categories", "/searches/new?from=facilities" ].each do |path|
      get path
    follow_redirect! if response.redirect?
      assert_response :success
    end
    post "/searches/post", params: { selected_action: "new", newname: "Local facilities", from: "facilities", state: "TX" }
    assert_response :redirect
    assert_equal "Local facilities", users(:bob).searches.last.save_name
    get "/searches/list"
    assert_response :success
  end
  test "saving and cancelling a shelter condition edit return to its shelter" do
    need = Need.first
    get "/conditions/list"
    get edit_condition_path(need), params: { return_to_shelter: "1" }
    assert_select "a[href=?]", shelter_path(need.shelter_id), text: "Cancel"
    assert_select "input[name=return_to_shelter][value='1']"
    patch condition_path(need), params: { return_to_shelter: "1", need: { urgency: 4 } }
    assert_redirected_to shelter_path(need.shelter_id)
    assert_equal 4, need.reload[:urgency]
  end
end
