require "test_helper"

class FacilityGeocoderTest < ActiveSupport::TestCase
  def geocoder_with(hits)
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    queries = []
    geocoder.define_singleton_method(:nominatim_search) { |query, country, _feature = nil| queries << [ query, country ]; hits[query] }
    [ geocoder, queries ]
  end

  test "a facility without a city is placed at its country, marked approximate" do
    shelter = Shelter.new(name: "All Hands and Hearts", country: "NP", town: "", state: "")
    geocoder, queries = geocoder_with("Nepal" => { "lat" => "28.4", "lon" => "84.0" })
    result = geocoder.nominatim(shelter)
    assert_equal [ [ "Nepal", "np" ] ], queries
    assert_equal "region", result.precision
    shelter.geocode_precision = result.precision
    assert shelter.approximate_location?
  end

  test "a US facility without a city is placed at its state" do
    shelter = Shelter.new(name: "Statewide Hotline", country: "US", town: "", state: "ma")
    geocoder, queries = geocoder_with("Massachusetts, United States" => { "lat" => "42.3", "lon" => "-71.8", "address" => { "ISO3166-2-lvl4" => "US-MA" } })
    assert_equal "region", geocoder.nominatim(shelter)&.precision
    assert_includes queries, [ "Massachusetts, United States", "us" ]
  end

  test "state codes are spelled out, so LA is Louisiana, not Los Angeles" do
    shelter = Shelter.new(name: "Young Lawyers", country: "US", town: "", state: "LA")
    geocoder, queries = geocoder_with("Louisiana, United States" => { "lat" => "30.9", "lon" => "-92.0", "address" => { "ISO3166-2-lvl4" => "US-LA" } })
    assert_in_delta 30.9, geocoder.nominatim(shelter).latitude
    assert_equal [ [ "Louisiana, United States", "us" ] ], queries
  end

  test "a match in another state is skipped" do
    shelter = Shelter.new(name: "Chamber of Commerce", country: "US", town: "Columbus", state: "MS")
    ohio = { "lat" => "39.96", "lon" => "-83.0", "address" => { "ISO3166-2-lvl4" => "US-OH" } }
    mississippi = { "lat" => "32.7", "lon" => "-89.7", "address" => { "ISO3166-2-lvl4" => "US-MS" } }
    geocoder, = geocoder_with("Columbus, Mississippi" => ohio, "Mississippi, United States" => mississippi)
    result = geocoder.nominatim(shelter)
    assert_equal [ 32.7, "region" ], [ result.latitude, result.precision ]
  end

  test "a wrong county does not hide the city" do
    shelter = Shelter.new(name: "Otto's Angels", country: "US", town: "New Iberia", parish: "Lafayette", state: "LA")
    geocoder, queries = geocoder_with("New Iberia, Louisiana" => { "lat" => "30.0", "lon" => "-91.8", "address" => { "ISO3166-2-lvl4" => "US-LA" } })
    assert_equal "town", geocoder.nominatim(shelter).precision
    assert_equal [ "New Iberia, Lafayette, Louisiana", "New Iberia, Louisiana" ], queries.map(&:first)
  end

  test "the state fallback asks for the state, so Washington is not Washington, DC" do
    shelter = Shelter.new(name: "FEMA DRC", country: "US", town: "Monroe, Chehalis, Auburn", state: "WA")
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    asked = []
    geocoder.define_singleton_method(:nominatim_search) do |query, _country, feature = nil|
      asked << [ query, feature ]
      { "lat" => "47.3", "lon" => "-120.5", "address" => { "ISO3166-2-lvl4" => "US-WA" } } if feature == "state"
    end
    assert_in_delta 47.3, geocoder.nominatim(shelter).latitude
    assert_includes asked, [ "Washington, United States", "state" ]
  end

  test "coordinates typed as longitude latitude are swapped back" do
    shelter = Shelter.new(name: "Hospital", country: "HT", address: "-72.335 18.541")
    result = FacilityGeocoder.new(logger: Logger.new(nil)).embedded(shelter)
    assert_equal [ 18.541, -72.335 ], [ result.latitude, result.longitude ]
  end

  test "a city that cannot be found falls back to the country" do
    shelter = Shelter.new(name: "All Hearts and Hands, Nepal", country: "NP", town: "Sindhupalchok Hills")
    geocoder, queries = geocoder_with("Nepal" => { "lat" => "28.4", "lon" => "84.0" })
    assert_equal "region", geocoder.nominatim(shelter).precision
    assert_equal [ [ "Sindhupalchok Hills", "np" ], [ "Nepal", "np" ] ], queries
  end

  test "a country OpenStreetMap does not map as a country is still found by name" do
    shelter = Shelter.new(name: "Gaza Kitchen", country: "PS", town: "Nowhere Camp")
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    asked = []
    geocoder.define_singleton_method(:nominatim_search) do |query, _country, feature = nil|
      asked << [ query, feature ]
      { "lat" => "31.9", "lon" => "35.2" } if query == "Palestine" && feature.nil?
    end
    assert_equal "region", geocoder.nominatim(shelter).precision
    assert_equal [ [ "Nowhere Camp", nil ], [ "Palestine", "country" ], [ "Palestine", nil ] ], asked
  end

  test "a placeholder city goes straight to the state or country, never to a town of that name" do
    { "Statewide" => "MA", "various" => "TN", "All" => "LA", " n/a " => "ND", "INDEX" => "NC", "-" => "SC", "" => "MA" }.each do |town, state|
      name = Country::US_STATE_NAMES[state]
      shelter = Shelter.new(name: "Hotline", country: "US", town: town, state: state, address: "PO Box 12\n100 Main Street")
      box = MapRegions::STATE_BOXES[state]
      hit = { "lat" => ((box[0] + box[1]) / 2).to_s, "lon" => ((box[2] + box[3]) / 2).to_s, "address" => { "ISO3166-2-lvl4" => "US-#{state}" } }
      geocoder, queries = geocoder_with(Hash.new(hit))
      assert_equal "region", geocoder.nominatim(shelter).precision, town
      assert_equal [ [ "#{name}, United States", "us" ] ], queries, town
      assert_nil geocoder.us_street(shelter), town
    end
    shelter = Shelter.new(name: "All Hands", country: "NP", town: "Countrywide")
    geocoder, queries = geocoder_with("Nepal" => { "lat" => "28.4", "lon" => "84.0" })
    assert_equal "region", geocoder.nominatim(shelter).precision
    assert_equal [ [ "Nepal", "np" ] ], queries
    assert_equal "Tōkyō", FacilityGeocoder.real_town(" Tōkyō ")
    assert_equal "東京", FacilityGeocoder.real_town("東京")
    assert_equal "Allen", FacilityGeocoder.real_town("Allen")
  end

  test "a US match without a state is not trusted" do
    shelter = Shelter.new(name: "Food Bank", country: "US", town: "Monroe", state: "LA")
    geocoder, = geocoder_with("Monroe, Louisiana" => { "lat" => "32.5", "lon" => "-92.1" },
                              "Louisiana, United States" => { "lat" => "30.9", "lon" => "-92.0", "address" => { "ISO3166-2-lvl4" => "US-LA" } })
    assert_equal [ 30.9, "region" ], geocoder.nominatim(shelter).then { [ _1.latitude, _1.precision ] }
  end

  test "a non-US state code is never asked for on its own" do
    shelter = Shelter.new(name: "Relief Office", country: "CA", town: "", state: "ON")
    geocoder, queries = geocoder_with("Canada" => { "lat" => "56.1", "lon" => "-106.3" })
    assert_equal "region", geocoder.nominatim(shelter).precision
    assert_equal [ [ "Canada", "ca" ] ], queries
  end

  test "a match outside the facility's state or country is skipped" do
    shelter = Shelter.new(name: "Presbyterian World Service", country: "CA", town: "Toronto")
    geocoder, = geocoder_with("Toronto" => { "lat" => "0.497", "lon" => "29.44" }, "Canada" => { "lat" => "56.1", "lon" => "-106.3" })
    assert_equal [ 56.1, "region" ], geocoder.nominatim(shelter).then { [ _1.latitude, _1.precision ] }
  end

  test "typed coordinates are swapped into the facility's country, or ignored when they cannot be right" do
    swapped = Shelter.new(name: "Miragoane Hospital", country: "HT", address: "X_DDS Y_DDS\n-73.095222\t18.442638")
    result = FacilityGeocoder.new(logger: Logger.new(nil)).embedded(swapped)
    assert_equal [ 18.442638, -73.095222 ], [ result.latitude, result.longitude ]
    typo = Shelter.new(name: "Bon Berger", country: "HT", address: "18.4323 -145.708933\n12eme des Fouques")
    assert_nil FacilityGeocoder.new(logger: Logger.new(nil)).embedded(typo)
  end

  test "positions outside the facility's state are never saved" do
    shelter = Shelter.create!(name: "Food Bank of Iowa", country: "US", state: "IA", town: "Des Moines")
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    geocoder.define_singleton_method(:nominatim) { |_| FacilityGeocoder::Result.new(34.05, -118.24, "nominatim", "town") }
    stats = geocoder.run(Shelter.where(id: shelter.id))
    assert_equal 1, stats[:rejected]
    assert_nil shelter.reload.latitude
  end

  test "a lookup with no answer is marked failed, one that finds nothing not found (bug bash 261019-009)" do
    down = Shelter.create!(name: "Down Day Pantry", country: "HT", town: "Jacmel", geocode_status: "pending")
    nowhere = Shelter.create!(name: "Nowhere Pantry", country: "HT", town: "Nowhere", geocode_status: "pending")
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    geocoder.define_singleton_method(:nominatim_hits) do |query, _country, _feature, _limit|
      @lookup_failed = true if query.include?("Jacmel")
      []
    end
    stats = geocoder.run(Shelter.where(id: [ down.id, nowhere.id ]))
    assert_equal [ 1, 1 ], stats.values_at(:failed, :not_found)
    assert_equal "failed", down.reload.geocode_status
    assert_equal "not_found", nowhere.reload.geocode_status
  end

  test "a facility placed on the map has no lookup status left" do
    shelter = Shelter.create!(name: "Placed Pantry", country: "HT", town: "Jacmel", geocode_status: "failed")
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    geocoder.define_singleton_method(:nominatim) { |_| FacilityGeocoder::Result.new(18.23, -72.53, "nominatim", "town") }
    geocoder.run(Shelter.where(id: shelter.id))
    assert_nil shelter.reload.geocode_status
    assert_equal "placed", shelter.map_lookup_state
  end

  test "a US state must be a real one, or US for Nationwide (bug bash 261018-011)" do
    assert Shelter.new(name: "Convoy of Hope", country: "US", state: "US").valid?(:create)
    shelter = Shelter.new(name: "Convoy of Hope", country: "US", town: "Regional Southeastern US", state: "ZZ")
    shelter.valid?(:create)
    assert_not_empty shelter.errors[:state]
    shelter.state = " la "
    shelter.valid?(:create)
    assert_equal [ "LA", [] ], [ shelter.state, shelter.errors[:state] ]
  end

  test "new facilities no longer need a city" do
    shelter = Shelter.new(name: "Countrywide Kitchen", country: "NP")
    shelter.valid?(:create)
    assert_empty shelter.errors[:town]
  end
end
