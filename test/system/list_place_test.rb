require "application_system_test_case"

# A list keeps its place in the tab: coming back with Back or a reload (as when Chrome reloads a
# sleeping tab) shows the same sort and page with the facility last opened marked (bug bash 261116-002).
class ListPlaceSystemTest < ApplicationSystemTestCase
  setup do
    45.times { |n| Shelter.create!(name: format("Place Test Pantry %02d", n), town: "Austin", state: "TX", country: "US", status: 1, facility_type: 2) }
  end

  def grid(script) = evaluate_script("document.querySelector('table[data-server-grid=true]').gridApi.#{script}")
  def sorted = grid("getColumnState().filter(c => c.sort).map(c => c.colId + ' ' + c.sort)")

  test "back and reload return to the same sort, page and facility; a fresh visit starts over" do
    visit "/facilities/list?q=Place+Test"
    execute_script("sessionStorage.setItem('grid-page-size', '20')")
    visit "/facilities/list?q=Place+Test"
    assert_selector ".results-grid .ag-row", text: "Place Test Pantry"
    grid("applyColumnState({ state: [{ colId: 'shelters.name', sort: 'desc' }], defaultState: { sort: null } })")
    assert_selector ".results-grid .ag-row[row-index='0']", text: "Place Test Pantry 44"
    grid("paginationGoToPage(1)")
    assert_selector ".results-grid .ag-row[row-index='20']", text: "Place Test Pantry 24"
    within(".results-grid .ag-row[row-index='22']") { click_link "Place Test Pantry 22" }
    assert_current_path %r{/shelters/\d+}

    go_back
    assert_selector ".ag-row.grid-row-opened", text: "Place Test Pantry 22"
    assert_equal 1, grid("paginationGetCurrentPage()")
    assert_equal [ "shelters.name desc" ], sorted
    assert evaluate_script("(() => { const r = document.querySelector('.grid-row-opened').getBoundingClientRect(); return r.top >= 0 && r.bottom <= innerHeight; })()"), "the marked facility is on screen"

    execute_script("location.reload()")
    assert_selector ".ag-row.grid-row-opened", text: "Place Test Pantry 22"
    assert_equal 1, grid("paginationGetCurrentPage()")

    visit "/facilities/list?q=Place+Test"
    assert_selector ".results-grid .ag-row", text: "Place Test Pantry"
    assert_equal 0, grid("paginationGetCurrentPage()")
    assert_no_selector ".ag-row.grid-row-opened"
  end
end
