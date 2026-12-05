require "test_helper"


class FaqCategoriesControllerTest < ActionController::TestCase
  fixtures :faq_categories

  def setup
    @controller = FaqCategoriesController.new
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

    assert_not_nil @controller.view_assigns["faq_categories"]
  end

  def test_show
    get :show, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["faq_category"]
    assert @controller.view_assigns["faq_category"].valid?
  end

  def test_new
    get :new

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["faq_category"]
  end

  def test_create
    num_faq_categories = FaqCategory.count

    post :create, params: { faq_category: { name: "New record" } }

    assert_response :redirect
    assert_redirected_to action: "list"

    assert_equal num_faq_categories + 1, FaqCategory.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["faq_category"]
    assert @controller.view_assigns["faq_category"].valid?
  end

  def test_update
    patch :update, params: { id: 1, faq_category: { name: "New record" } }
    assert_response :redirect
    assert_redirected_to action: "list"
  end

  def test_destroy
    assert_not_nil FaqCategory.find(2)

    delete :destroy, params: { id: 2 }
    assert_response :redirect
    assert_redirected_to action: "list"

    assert_raise(ActiveRecord::RecordNotFound) {
      FaqCategory.find(2)
    }
  end

  def test_destroy_with_questions_is_refused
    delete :destroy, params: { id: 1 }
    assert_redirected_to action: "edit", id: 1
    assert FaqCategory.exists?(1)
  end
end
