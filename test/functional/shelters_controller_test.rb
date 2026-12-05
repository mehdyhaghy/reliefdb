require "test_helper"


class SheltersControllerTest < ActionController::TestCase
  fixtures :shelters

  def setup
    @controller = SheltersController.new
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
    assert_redirected_to controller: "facilities", action: "list"
  end

  def test_show
    get :show, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["shelter"]
    assert @controller.view_assigns["shelter"].valid?
  end

  def test_new
    get :new

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["shelter"]
  end

  def test_create
    num_shelters = Shelter.count

    post :create, params: { shelter: { name: "New shelter", town: "Austin", state: "TX", country: "US", status: 1, facility_type: 1 } }

    assert_response :redirect
    assert_redirected_to action: "show", id: Shelter.last.id

    assert_equal num_shelters + 1, Shelter.count
  end

  def test_edit
    get :edit, params: { id: 1 }

    assert_response :success
    assert_select "html"

    assert_not_nil @controller.view_assigns["shelter"]
    assert @controller.view_assigns["shelter"].valid?
  end

  test "edit offers a single suggested input and preserves stored dropdown selections" do
    shelter = shelters(:first_shelter)
    shelter.update_columns(organization: "Local Relief", hours: "9–5", facility_type: 1, status: 1, forklift: 2)
    get :edit, params: { id: shelter.id }
    assert_response :success
    %w[organization hours].each do |field|
      assert_select "input[name='shelter[#{field}]'][list='shelter_#{field}_suggestions']", count: 1
      assert_select "select[name='suggested_#{field}']", count: 0
      assert_select "datalist#shelter_#{field}_suggestions option[value=?]", shelter[field]
    end
    %w[facility_type status].each do |field|
      assert_select "select[name='shelter[#{field}]'] option[selected][value=?]", shelter[field].to_s
    end
    patch :update, params: { id: shelter.id, shelter: { organization: "New custom organization", hours: "By appointment" } }
    assert_response :redirect
    assert_equal "New custom organization", shelter.reload.organization
    assert_equal "By appointment", shelter.hours
    assert_equal 2, shelter[:forklift], "Removing a control must not erase existing values"
  end

  def test_update
    patch :update, params: { id: 1, shelter: { name: "New shelter", state: "TX", status: 1, facility_type: 1 } }
    assert_response :redirect
    assert_redirected_to action: "show", id: 1
  end

  def test_destroy
    assert_not_nil Shelter.find(1)

    delete :destroy, params: { id: 1 }
    assert_response :redirect
    assert_redirected_to controller: "facilities", action: "list"

    # Archived: hidden, but kept for an admin to bring back online.
    assert_raise(ActiveRecord::RecordNotFound) { Shelter.find(1) }
    assert Shelter.unscoped.find(1).archived?
  end
end
