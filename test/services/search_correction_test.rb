require "test_helper"

class SearchCorrectionTest < ActiveSupport::TestCase
  setup do
    Rails.cache.clear
    Shelter.create!(name: "Harbor Food Pantry", town: "Boston", state: "MA", country: "US", status: 1, facility_type: 2)
    Shelter.create!(name: "Mountain Relief", town: "Kathmandu", country: "NP", status: 1, facility_type: 6)
  end

  test "a small typo searches for the closest known word" do
    assert_equal [ "boston", true ], SearchCorrection.resolve("Bostn")
    assert_equal [ "nepal", true ], SearchCorrection.resolve("Nepall")
  end

  test "searches that match are left alone, and unknown words are not guessed" do
    assert_equal [ "Boston", false ], SearchCorrection.resolve("Boston")
    assert_equal [ "xqzvw", false ], SearchCorrection.resolve("xqzvw")
  end
end
