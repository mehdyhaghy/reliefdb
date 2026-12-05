require "test_helper"

# Miles on English pages, kilometres in the other languages; the US-only "County" suffix.
class DistanceHelperTest < ActionView::TestCase
  include SheltersHelper
  include ERB::Util

  test "match radius and distances in the page's units" do
    assert_equal "50 mi", radius_label(50)
    assert_equal "8 mi", distance_label(12_875)
    I18n.with_locale(:es) do
      assert_equal "80 km", radius_label(50)
      assert_equal "13 km", distance_label(12_875)
    end
  end

  test "a county is called a County only in the US" do
    shelter = Shelter.new(town: "", parish: "Harrison", region: "", state: "TX", country: "US")
    assert_includes town_or_parish(shelter), "Harrison County"
    shelter.assign_attributes(parish: "Ouest", state: "", country: "HT")
    assert_includes town_or_parish(shelter), "(Ouest)"
  end
end
