require "test_helper"

class FacilityCleanupTest < ActiveSupport::TestCase
  def facility(name, **attributes)
    Shelter.new(name: name, **attributes).tap { |shelter| shelter.save!(validate: false) }
  end

  test "dry run reports junk without changing anything" do
    junk = facility("DELETE - duplicate")
    result = FacilityCleanup.new.run
    assert_includes result.archived, junk
    assert Shelter.exists?(junk.id)
  end

  test "archives junk and keeps real names" do
    junk = [ facility("delete"), facility("Duplicate record"), facility("Delete1"), facility("BLANK"), facility("."), facility("dupe of 5628"),
             facility("test"), facility("TESTING"), facility("Terra Test"), facility("SERVER MIGRATION TEST, please ignore"),
             facility("Katie Rast’s Test Site"), facility("Sawyerville Relief Center (DUPLICATE RECORD - CHECK)") ]
    keep = [ facility("Dupont Community Center"), facility("COVID-19 Test Site Finder"), facility("HC PM Test 2"),
             facility("Food Bank (possible duplicate)") ]
    result = FacilityCleanup.new(apply: true).run
    junk.each { |shelter| assert Shelter.unscoped.find(shelter.id).archived?, shelter.name }
    keep.each { |shelter| assert Shelter.exists?(shelter.id), shelter.name }
    assert_includes result.review.map(&:name), "Food Bank (possible duplicate)"
  end

  test "fills a missing state from the address or a US ZIP, never from a foreign postcode" do
    from_address = facility("World Wide Village", address: "Headquarters:\n616 Sims Avenue\nSt. Paul, MN 55130")
    from_zip = facility("Limestone Baptist Association", town: "Athens", zip: 35611, latitude: 34.79, longitude: -86.97)
    foreign = facility("Access Aid International", town: "Melbourne", zip: 3004, latitude: -37.83, longitude: 145.12,
                       address: "PO BOX 6086\nSt Kilda Road\nVictoria, Australia")
    FacilityCleanup.new(apply: true).run
    assert_equal [ "MN", "US" ], from_address.reload.values_at(:state, :country)
    assert_equal [ "AL", "US" ], from_zip.reload.values_at(:state, :country)
    assert_nil foreign.reload.state
  end

  test "US records get the state of their address, town or ZIP, never of map coordinates" do
    head_office = facility("National Organization on Disability", country: "US", town: "Washington, DC")
    by_zip = facility("Lutheran Disaster Response", country: "US", town: "Chicago", zip: 60631)
    misplaced = facility("Special Olympics", country: "US", address: "1133 19th Street, N.W.\nWashington, DC 20036", latitude: 39.27, longitude: -81.54)
    no_clue = facility("Food Stamps Assistance Hotline", country: "US", latitude: 39.27, longitude: -81.54)
    FacilityCleanup.new(apply: true).run
    assert_equal "DC", head_office.reload.state
    assert_equal "IL", by_zip.reload.state
    assert_equal "DC", misplaced.reload.state
    assert_nil no_clue.reload.state
  end

  test "fills the country from a nationwide or worldwide region" do
    national = facility("Mitsubishi Foundation Grants", region: "NATIONWIDE")
    world = facility("Hands On Worldwide", region: "Worldwide")
    FacilityCleanup.new(apply: true).run
    assert_equal "US", national.reload.country
    assert_equal "ALL", world.reload.country
  end

  test "ZIP prefixes map to states" do
    assert_equal "MA", FacilityCleanup.state_for_zip(1550)
    assert_equal "DC", FacilityCleanup.state_for_zip(20006)
    assert_equal "TX", FacilityCleanup.state_for_zip(73301)
    assert_equal "CA", FacilityCleanup.state_for_zip(94103)
    assert_nil FacilityCleanup.state_for_zip(0)
  end
end
