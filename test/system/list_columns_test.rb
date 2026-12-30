require "application_system_test_case"

# Short columns are as narrow as their heading, headings are not cut off, and Org and County
# wait in the Columns menu (bug bash 261209-005, 261215-001).
class ListColumnsSystemTest < ApplicationSystemTestCase
  WIDTHS = "Object.fromEntries(document.querySelector('table.data-grid').gridApi.getAllDisplayedColumns().map(c => [c.getColId(), c.getActualWidth()]))".freeze
  CUT = "[...document.querySelectorAll('.results-grid .ag-header-cell')].filter(cell => /country|state|updated_at|qty_needed|surplus/.test(cell.getAttribute('col-id'))).map(cell => cell.querySelector('.ag-header-cell-text')).filter(text => text.scrollWidth > text.clientWidth + 1).map(text => text.textContent)".freeze

  test "short columns are narrow and their headings are whole in every language" do
    [ "", "/es", "/fr", "/pt-br" ].each do |prefix|
      visit "#{prefix}/conditions/listall"
      assert_selector ".results-grid .ag-row"
      widths = evaluate_script(WIDTHS)
      assert_operator widths["shelters.state"], :<, 100, prefix
      assert_operator widths["items.name"] || widths["items.name as item_name"], :>=, 200, prefix
      assert_not_includes widths.keys, "shelters.organization"
      assert_not_includes widths.keys, "shelters.parish"
      assert_empty evaluate_script(CUT), prefix
    end
  end
end
