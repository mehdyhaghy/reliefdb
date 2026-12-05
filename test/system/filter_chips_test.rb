require "application_system_test_case"

# Active list filters show as chips beside the count; removing one updates the list and
# the tab's remembered filters, so it does not come back on reload.
class FilterChipsSystemTest < ApplicationSystemTestCase
  setup { shelters(:another_shelter).update_columns(state: "MA") }

  def count_text = find("p.grid-count [data-grid-count-text]").text

  def filter_state(value)
    assert_selector ".results-grid .ag-row"
    execute_script(<<~JS, value)
      document.querySelector("table[data-server-grid=true]").gridApi.setFilterModel({ "shelters.state": { filterType: "text", type: "equals", filter: arguments[0] } });
    JS
  end

  def remembered_place = evaluate_script("sessionStorage.getItem('grid-place-filters')")

  test "a column filter shows as a chip and removing it lists everything again" do
    visit "/facilities/list"
    everything = count_text
    filter_state("MA")
    assert_selector "[data-grid-chips] button.filter-chip", text: "State: MA"
    assert_selector "p.grid-count [data-grid-count-text]", text: "1 facility"
    assert_selector "a#list-clear", visible: true
    assert_includes remembered_place, "MA"
    # The filter follows the tab: a plain visit shows it again, with its chip.
    visit "/facilities/list"
    assert_selector "[data-grid-chips] button.filter-chip", text: "State: MA"
    assert_selector "p.grid-count [data-grid-count-text]", text: "1 facility"

    find("button[aria-label='Remove filter State: MA']").click
    assert_no_selector "[data-grid-chips] button"
    assert_selector "p.grid-count [data-grid-count-text]", exact_text: everything
    assert_selector "a#list-clear", visible: :hidden
    assert_nil remembered_place
    assert_no_match(/grid_filters=.+/, current_url)

    visit "/facilities/list"
    assert_selector ".results-grid .ag-row"
    assert_no_selector "[data-grid-chips] button"
    assert_selector "p.grid-count [data-grid-count-text]", exact_text: everything
  end

  test "Clear removes the search and the remembered column filters" do
    visit "/facilities/list"
    everything = count_text
    filter_state("MA")
    assert_selector "[data-grid-chips] button.filter-chip", text: "State: MA"
    visit "/facilities/list?q=Austin"
    assert_selector "[data-grid-chips] button.filter-chip", text: "Search: Austin"
    assert_selector "[data-grid-chips] button.filter-chip", text: "State: MA"
    click_on "Clear"
    assert_selector ".results-grid .ag-row"
    assert_no_selector "[data-grid-chips] button"
    assert_selector "p.grid-count [data-grid-count-text]", exact_text: everything
    assert_nil remembered_place

    # Availability/Needs, opened in the same tab, does not bring the filter back either.
    visit "/conditions/list"
    assert_selector ".results-grid"
    assert_no_selector "[data-grid-chips] button"
  end

  test "phones remove a chip by reloading the cards without it" do
    current_window.resize_to(390, 900)
    visit "/facilities/list"
    everything = count_text
    visit "/facilities/list?#{{ grid_filters: { "shelters.state" => { filterType: "text", type: "equals", filter: "MA" } }.to_json }.to_query}"
    assert_selector "table.card-table"
    assert_selector "p.grid-count [data-grid-count-text]", text: "1 facility"
    click_on "Clear all"
    assert_no_selector "[data-grid-chips] button"
    assert_selector "p.grid-count [data-grid-count-text]", exact_text: everything
    visit "/facilities/list"
    assert_no_selector "[data-grid-chips] button"
  ensure
    current_window.resize_to(1400, 1000)
  end
end
