require "test_helper"

class FacilityTextSearchTest < ActiveSupport::TestCase
  setup do
    @crisis = Shelter.create!(name: "Crisis Alert Map", town: "Bangui", country: "CF", status: 1, facility_type: 2)
    @fund = Shelter.create!(name: "African Relief Fund", town: "Lagos", country: "NG", status: 1, facility_type: 2)
    @harbor = Shelter.create!(name: "Harbor Food Pantry", organization: "Red Cross", town: "Boston", state: "MA", country: "US", status: 1, facility_type: 2)
    @inspiritus = Shelter.create!(name: "Inspiritus", town: "Atlanta", state: "GA", country: "US", status: 1, facility_type: 2)
  end

  def found(term, **options) = Shelter.where(*FacilityTextSearch.condition(term, **options)).pluck(:id)

  test "every word must appear somewhere, in any order, whole or as part of a word (bug bash 261123-003)" do
    assert_includes found("africa"), @fund.id
    assert_equal [ @crisis.id ], found("central african republic") & [ @crisis.id, @fund.id ]
    assert_includes found("cross boston pantry"), @harbor.id
    refute_includes found("boston lagos"), @harbor.id
  end

  test "spelling stays exact, and a state code or a question mark still works (bug bash 261019-001)" do
    assert_equal [ @inspiritus.id ], found("Inspiritus") & [ @crisis.id, @fund.id, @harbor.id, @inspiritus.id ]
    assert_empty found("Inspiritis") & [ @inspiritus.id ]
    assert_includes found("MA"), @harbor.id
    assert_empty found("what?") & [ @harbor.id ]
  end

  test "africa, asia or europe finds the countries on that continent (bug bash 261124-002)" do
    hospital = Shelter.create!(name: "Kenyatta National Hospital", town: "Nairobi", country: "KE", status: 1, facility_type: 2)
    assert_includes found("africa"), hospital.id
    assert_includes found("hospital africa"), hospital.id
    assert_includes found("hospital afr"), hospital.id
    refute_includes found("pantry africa"), hospital.id
    refute_includes found("europe"), hospital.id
    refute_includes found("asia"), hospital.id
    clinic = Shelter.create!(name: "Kathmandu Clinic", town: "Kathmandu", country: "NP", status: 1, facility_type: 2)
    assert_includes found("clinic asia"), clinic.id
    lyon = Shelter.create!(name: "Lyon Aid", town: "Lyon", country: "FR", status: 1, facility_type: 2)
    assert_includes found("europ"), lyon.id
    refute_includes found("america"), @harbor.id
  end

  test "a US state name finds facilities in that state (bug bash 261201-001)" do
    jackson = Shelter.create!(name: "Cooperation Jackson", town: "Jackson", state: "MS", country: "US", status: 1, facility_type: 2)
    assert_includes found("cooperation jackson mississippi"), jackson.id
    assert_includes found("Massachusetts pantry"), @harbor.id
    refute_includes found("cooperation jackson georgia"), jackson.id
    ozark = Shelter.create!(name: "Ozark Aid", town: "Fayetteville", state: "AR", country: "US", status: 1, facility_type: 2)
    refute_includes found("kansas"), ozark.id
    assert_includes found("arkansas"), ozark.id
  end

  test "listed items count when asked for" do
    item = Item.create!(name: "Wool Blankets")
    Need.create!(shelter: @harbor, item: item, qty_needed: 3, urgency: 3)
    assert_includes found("boston blankets", items: :all), @harbor.id
    refute_includes found("boston blankets"), @harbor.id
  end
end
