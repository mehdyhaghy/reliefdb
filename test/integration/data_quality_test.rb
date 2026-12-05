require "test_helper"

class DataQualityTest < ActionDispatch::IntegrationTest
  setup do
    @junk = Shelter.order(:id).first
    @junk.update_columns(name: "00 * * DATABASE NOTE", main_phone: "SCROLL DOWN", town: "", state: "", latitude: nil, longitude: nil, updated_at: Time.utc(2007, 5, 1))
    Category.create!(name: "00 * * KEY ITEMS * *")
  end

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "admins see each check with counts and edit links" do
    sign_in
    get data_quality_admin_index_path
    assert_response :success
    %w[needs_attention missing_address missing_town_or_state missing_zip bad_us_zip no_contact junk_phone unknown_type unknown_status
       odd_name no_coordinates stale odd_category].each do |key|
      assert_select "tr##{key}"
    end
    assert_select "tr#odd_category li", text: /00 \* \* KEY ITEMS \* \*/
    get "/admin/data_quality/junk_phone"
    assert_select "a[href=?]", "/shelters/#{@junk.id}/edit"
  end

  test "phone check ignores extensions" do
    @junk.update_columns(main_phone: "(555) 123-4567 ext. 12")
    junk_phone = DataQualityReport.new.checks.find { |check| check.key == :junk_phone }
    assert_not_includes junk_phone.records, @junk
  end

  test "dashboard links to the report" do
    sign_in
    get "/admin/list"
    assert_select "a[href=?]", data_quality_admin_index_path
  end

  test "visitors and users without write access cannot open the report; editors can, from their menu (bug bash 261019-003)" do
    get data_quality_admin_index_path
    assert_response :redirect
    users(:bob).update_columns(priv_admin: false, priv_write: false)
    sign_in
    get data_quality_admin_index_path
    assert_response :forbidden
    assert_no_match(/SCROLL DOWN/, response.body)
    users(:bob).update_columns(priv_write: true)
    get data_quality_admin_index_path
    assert_response :success
    assert_select ".user-nav a[href=?]", data_quality_admin_index_path
    assert_select "nav.breadcrumb", count: 0
  end
end
