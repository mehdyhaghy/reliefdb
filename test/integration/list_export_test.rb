require "test_helper"
require "zip"

# Excel downloads of the facility and availability lists.
class ListExportTest < ActionDispatch::IntegrationTest
  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  # All text in the workbook's first sheet (inline strings).
  def sheet_text(body)
    text = nil
    Zip::File.open_buffer(StringIO.new(body)) { |zip| text = zip.read("xl/worksheets/sheet1.xml") }
    text
  end

  test "downloads need a signed-in user" do
    get "/facilities/list.xlsx"
    assert_redirected_to login_user_index_path
    get "/conditions/list.xlsx"
    assert_redirected_to login_user_index_path
    get "/facilities/list.pdf"
    assert_redirected_to login_user_index_path
    get "/facilities/list"
    assert_select "a[data-grid-export][href*='.xlsx']", count: 0
    assert_select "a[data-grid-export][href*='.pdf']", count: 0
    sign_in
    get "/facilities/list"
    assert_select "a[data-grid-export][href*='.pdf']", count: 1
  end

  test "the facility download holds the filtered list with links" do
    sign_in
    get "/facilities/list"
    assert_select "a[data-grid-export][href^='/facilities/list.xlsx']", /Download Excel/
    get "/facilities/list.xlsx", params: { q: "Test Shelter Two" }
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
    assert_match(/facilities-\d{4}-\d{2}-\d{2}\.xlsx/, response.headers["Content-Disposition"])
    text = sheet_text(response.body)
    assert_includes text, "Test Shelter Two"
    assert_includes text, shelter_url(Shelter.find_by!(name: "Test Shelter Two"))
    assert_not_includes text, ">Test Shelter<"
  end

  test "the availability download follows the need/available filter" do
    shelter = shelters(:first_shelter)
    item = Item.first
    Need.create!(shelter: shelter, item: item, urgency: 1)
    sign_in
    get "/conditions/listall"
    assert_select "a[data-grid-export][href^='/conditions/list.xlsx']"
    get "/conditions/list.xlsx", params: { avail_need: "Need" }
    assert_response :success
    text = sheet_text(response.body)
    assert_includes text, item.name
    assert_includes text, "Needed"
  end

  test "a list longer than the limit says the download holds only the first rows" do
    stub = ListSpreadsheet::MAX_ROWS
    ListSpreadsheet.send(:remove_const, :MAX_ROWS)
    ListSpreadsheet.const_set(:MAX_ROWS, 1)
    sign_in
    get "/facilities/list.xlsx"
    assert_includes sheet_text(response.body), "first 1 of"
  ensure
    ListSpreadsheet.send(:remove_const, :MAX_ROWS)
    ListSpreadsheet.const_set(:MAX_ROWS, stub)
  end

  test "cells that look like formulas stay text" do
    data = ListSpreadsheet.new(sheet_name: "Test", title: "T", headers: [ "A" ], rows: [ [ "=HYPERLINK(\"http://x\")" ] ]).render
    assert_not_includes sheet_text(data), "<f>"
  end
end
