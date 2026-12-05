require "test_helper"


class FaqEntriesControllerTest < ActionController::TestCase
  fixtures :faq_entries

  def setup
    @controller = FaqEntriesController.new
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

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["faq_entry"]
    assert @controller.view_assigns["faq_entry"].valid?
  end

  def test_new
    get :new

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["faq_entry"]
  end

  def test_create
    num_faq_entries = FaqEntry.count

    post :create, params: { faq_entry: { title: "New question", text: "Answer", faq_category_id: 1 } }

    assert_response :redirect
    assert_redirected_to action: "list"

    assert_equal num_faq_entries + 1, FaqEntry.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["faq_entry"]
    assert @controller.view_assigns["faq_entry"].valid?
  end

  def test_update
    patch :update, params: { id: 1, faq_entry: { title: "New question", text: "Answer", faq_category_id: 1 } }
    assert_response :redirect
    assert_redirected_to action: "list"
  end

  def test_destroy
    assert_not_nil FaqEntry.find(1)

    delete :destroy, params: { id: 1 }
    assert_response :redirect
    assert_redirected_to action: "list"

    assert_raise(ActiveRecord::RecordNotFound) {
      FaqEntry.find(1)
    }
  end
end
