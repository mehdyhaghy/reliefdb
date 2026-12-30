require "application_system_test_case"

# Rows per page: 100 by default, 20/50/100/200 or a typed number, and the choice follows the
# user to other lists in the same tab (bug bash 261114-003).
class PageSizeSystemTest < ApplicationSystemTestCase
  def page_size(selector = "table.data-grid") = evaluate_script("document.querySelector('#{selector}').gridApi.paginationGetPageSize()")

  test "lists start at 100 rows, offer a typed size, and remember it between lists" do
    visit "/facilities/list"
    assert_selector ".results-grid .ag-row"
    assert_equal 100, page_size
    assert_equal %w[20 50 100 200 Other…], all(".grid-tools .grid-page-size select option").map(&:text)

    find(".grid-tools .grid-page-size select").select("Other…")
    input = find(".grid-tools .grid-page-size input[type=number]")
    input.fill_in(with: "75")
    input.send_keys(:enter)
    assert_equal "75", find(".grid-tools .grid-page-size select").value
    assert_equal 75, page_size
    assert_equal "75", evaluate_script("sessionStorage.getItem('grid-page-size')")

    visit "/items/list"
    assert_selector ".results-grid .ag-row"
    assert_equal 75, page_size
    find(".grid-page-size select").select("200")
    assert_equal 200, page_size

    visit "/facilities/list"
    assert_selector ".results-grid .ag-row"
    assert_equal 200, page_size
  end
end
