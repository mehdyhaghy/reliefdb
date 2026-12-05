require "test_helper"
require "zip"

class AdminFacilityExportTest < ActionDispatch::IntegrationTest
  test "admins download every facility as XLSX" do
    closed = Shelter.first
    closed.update_columns(status: 3, notes: "=HYPERLINK(\"http://example.test\")\u0001")
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get list_admin_index_path
    assert_select "a[href=?]", admin_facilities_export_path, text: /Download XLSX/

    get admin_facilities_export_path
    assert_response :success
    assert_equal "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", response.media_type
    zip = Zip::File.open_buffer(StringIO.new(response.body))
    sheet = zip.read("xl/worksheets/sheet1.xml")
    xml = sheet + (zip.find_entry("xl/sharedStrings.xml") ? zip.read("xl/sharedStrings.xml") : "")
    assert_includes xml, "Facility URL"
    assert_includes xml, closed.name.encode(xml: :text)
    assert_not_includes sheet, "<f>", "text is never written as a formula"
    assert_equal Shelter.count + 1, sheet.scan("<row ").size
  end

  test "non-admins cannot export" do
    get admin_facilities_export_path
    assert_not_equal "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", response.media_type
  end
end
