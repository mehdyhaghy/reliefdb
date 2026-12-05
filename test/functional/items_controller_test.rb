require "test_helper"


class ItemsControllerTest < ActionController::TestCase
  fixtures :items

  def setup
    @controller = ItemsController.new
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
    assert_select "input[data-grid-quick-filter]"
    assert_select "td.item-name", count: Item.count

    get :list, params: { view: "categories" }
    assert_select ".hierarchy-category", count: Category.count
  end

  def test_show
    get :show, params: { id: 1 }
    assert_redirected_to controller: "conditions", action: "list", item: 1
  end

  def test_new
    get :new

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["item"]
  end

  def test_create
    num_items = Item.count

    post :create, params: { item: { name: "New record" } }

    assert_response :redirect
    assert_redirected_to action: "list"

    assert_equal num_items + 1, Item.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["item"]
    assert @controller.view_assigns["item"].valid?
  end

  def test_update
    patch :update, params: { id: 1, item: { name: "New record" } }
    assert_response :redirect
    assert_redirected_to action: "show", id: 1
  end

  def test_destroy
    assert_not_nil Item.find(1)

    delete :destroy, params: { id: 1 }
    assert_response :redirect
    assert_redirected_to action: "list"

    assert_raise(ActiveRecord::RecordNotFound) {
      Item.find(1)
    }
  end
end
