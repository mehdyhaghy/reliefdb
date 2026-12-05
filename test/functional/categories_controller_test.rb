require "test_helper"


class CategoriesControllerTest < ActionController::TestCase
  fixtures :categories

  def setup
    @controller = CategoriesController.new
    session[:user_id] = users(:bob).id
    session[:last_activity] = Time.current
    session[:credential_version] = users(:bob).credential_version
  end

  def test_index
    get :index
    assert_response :success
    assert_select "html"
  end

  def test_list
    get :list

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["categories"]
  end

  def test_show
    get :show, params: { id: 1 }
    assert_redirected_to controller: "conditions", action: "list", category: 1, item: "All"
  end

  def test_new
    get :new

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["category"]
  end

  def test_create
    num_categories = Category.count

    post :create, params: { category: { name: "New record" } }

    assert_response :redirect
    assert_redirected_to action: "list"

    assert_equal num_categories + 1, Category.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["category"]
    assert @controller.view_assigns["category"].valid?
  end

  def test_update
    patch :update, params: { id: 1, category: { name: "New record" } }
    assert_response :redirect
    assert_redirected_to action: "show", id: 1
  end

  def test_destroy
    assert_not_nil Category.find(1)

    delete :destroy, params: { id: 1 }
    assert_response :redirect
    assert_redirected_to action: "list"

    assert_raise(ActiveRecord::RecordNotFound) {
      Category.find(1)
    }
  end
end
