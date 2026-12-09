require "test_helper"

class GridColumnNamesTest < ActiveSupport::TestCase
  test "grid headers are kept per language" do
    english = I18n.with_locale(:en) { Condition.col_names }
    spanish = I18n.with_locale(:es) { Condition.col_names }
    assert_equal Condition.cols.size, english.size
    assert_equal "Name", english.first
    refute_equal english, spanish
    assert_equal I18n.with_locale(:es) { I18n.t("grid_columns.condition.name") }, spanish.first
    assert_equal Facility.cols.size, I18n.with_locale(:fr) { Facility.col_names }.size
  end
end
