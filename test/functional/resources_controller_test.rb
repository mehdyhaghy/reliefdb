require "test_helper"


class ResourcesControllerTest < ActionController::TestCase
  fixtures :resources

  def setup
    @controller = ResourcesController.new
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

    assert_not_nil @controller.view_assigns["resources"]
  end

  def test_show
    get :show, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["resource"]
    assert @controller.view_assigns["resource"].valid?
  end

  def test_new
    get :new

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["resource"]
  end

  def test_create
    num_resources = Resource.count

    post :create, params: { resource: { name: "New record" } }

    assert_response :redirect
    assert_redirected_to action: "list"

    assert_equal num_resources + 1, Resource.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["resource"]
    assert @controller.view_assigns["resource"].valid?
  end

  def test_update
    patch :update, params: { id: 1, resource: { name: "New record" } }
    assert_response :redirect
    assert_redirected_to action: "show", id: 1
  end

  def test_destroy
    assert_not_nil Resource.find(1)

    delete :destroy, params: { id: 1 }
    assert_response :redirect
    assert_redirected_to action: "list"

    assert_raise(ActiveRecord::RecordNotFound) {
      Resource.find(1)
    }
  end
end
