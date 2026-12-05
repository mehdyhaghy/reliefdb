require "test_helper"


class ConditionsControllerTest < ActionController::TestCase
  fixtures :conditions

  def setup
    @controller = ConditionsController.new
    session[:user_id] = users(:bob).id
    session[:last_activity] = Time.current
    session[:credential_version] = users(:bob).credential_version
  end

  def test_index
    get :index
    assert_response :redirect
  end

  def test_list
    get :list

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["conditions"]
  end

  def test_show
    get :show, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["condition"]
    assert @controller.view_assigns["condition"].valid?
  end

  def test_new
    get :new, params: { type: "Need", shelter: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["condition"]
  end

  def test_create
    num_conditions = Condition.count

    post :create, params: { type: "Need", shelter: 1, condition: { item_id: 1, qty_needed: 10, urgency: 1 } }

    assert_response :redirect
    assert_redirected_to controller: "shelters", action: "show", id: 1

    assert_equal num_conditions + 1, Condition.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["condition"]
    assert @controller.view_assigns["condition"].valid?
  end

  def test_update
    patch :update, params: { id: 1, condition: { item_id: 1, qty_needed: 10, urgency: 1 } }
    assert_response :redirect
    assert_redirected_to controller: "shelters", action: "show", id: 1
  end

  def test_destroy
    assert_not_nil Condition.find(1)

    delete :destroy, params: { id: 1 }
    assert_response :redirect
    assert_redirected_to controller: "shelters", action: "show", id: 1

    assert_raise(ActiveRecord::RecordNotFound) {
      Condition.find(1)
    }
  end
end
