require "test_helper"

class AdminFacilityColorsTest < ActionDispatch::IntegrationTest
  test "admin can change and reset facility type colors" do
    sign_in
    get list_admin_index_path
    assert_select "a[href=?]", facility_colors_admin_index_path
    get facility_colors_admin_index_path
    assert_response :success
    assert_select "input[type=color][name=?]", "colors[1]"

    patch facility_colors_admin_index_path, params: { colors: { "1" => "#123abc", "3" => Shelter::FacilityType.default_colors[3] } }
    assert_redirected_to facility_colors_admin_index_path
    assert_equal "#123ABC", Shelter::FacilityType.colors[1]
    assert_equal "#123ABC", Shelter::FacilityType.new(1).bgcolor
    assert_not FacilityTypeColor.exists?(facility_type: 3)

    patch facility_colors_admin_index_path, params: { reset: "1", colors: { "1" => "#123abc" } }
    assert_equal Shelter::FacilityType.default_colors[1], Shelter::FacilityType.colors[1]
  end

  test "admin can pick an icon per facility type; the map key and map pins use it" do
    sign_in
    get facility_colors_admin_index_path
    assert_select "select[name=?] option[selected][value=?]", "icons[12]", "tent"
    patch facility_colors_admin_index_path, params: { colors: { "1" => Shelter::FacilityType.default_colors[1] }, icons: { "1" => "bed", "12" => "tent" } }
    assert_redirected_to facility_colors_admin_index_path
    assert_equal "bed", Shelter::FacilityType.icons[1]
    record = FacilityTypeColor.find_by(facility_type: 1)
    assert_nil record.color, "the default color is not stored"
    assert_not FacilityTypeColor.exists?(facility_type: 12), "a type on both defaults has no row"
    get "/facilities/list"
    assert_select ".facility-type-legend .facility-type-swatch.has-icon svg", minimum: 1
    assert_includes css_select("#facility-type-icons").first.text, "\"1\":"

    patch facility_colors_admin_index_path, params: { icons: { "1" => "not-an-icon" } }
    assert_equal "bed", Shelter::FacilityType.icons[1], "unknown icons are rejected"
  end

  test "invalid colors are rejected without saving" do
    sign_in
    patch facility_colors_admin_index_path, params: { colors: { "1" => "#00FF00", "2" => "red;background:url(x)" } }
    assert_redirected_to facility_colors_admin_index_path
    assert_equal 0, FacilityTypeColor.count
  end

  test "non-admin users cannot view or change colors" do
    users(:bob).update_columns(priv_admin: false)
    sign_in
    get facility_colors_admin_index_path
    assert_response :forbidden
    patch facility_colors_admin_index_path, params: { colors: { "1" => "#000000" } }
    assert_response :forbidden
    assert_equal 0, FacilityTypeColor.count
  end

  test "facility list rows are shaded by facility type" do
    sign_in
    get "/facilities/list"
    assert_response :success
    assert_select ".facility-type-legend li", Shelter::FacilityType.selectable.size
    assert_select "tr.facility-type-row[style*=?]", "background-color: #"
  end

  private

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end
end
