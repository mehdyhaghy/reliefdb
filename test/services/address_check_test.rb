require "test_helper"

class AddressCheckTest < ActiveSupport::TestCase
  def geocoder(census: [], nominatim: [])
    geocoder = FacilityGeocoder.new
    geocoder.define_singleton_method(:census_candidates) { |_shelter, limit: 3| census.first(limit) }
    geocoder.define_singleton_method(:nominatim_candidates) { |_shelter, limit: 3| nominatim.first(limit) }
    geocoder
  end

  test "a Census match becomes a standard US address" do
    check = AddressCheck.new({ "address" => "4600 silver hill rd", "town" => "washington", "state" => "DC", "country" => "US" },
                             geocoder: geocoder(census: [ [ "4600 SILVER HILL RD NW, WASHINGTON, DC, 20233", 38.846, -76.927 ] ]))
    candidate = check.candidates.sole
    assert_equal "4600 Silver Hill Rd NW, Washington, DC, 20233", candidate.label
    assert_equal({ address: "4600 Silver Hill Rd NW", town: "Washington", state: "DC", zip: "20233", country: "US" }, candidate.fields)
    assert_equal %w[census address], [ candidate.source, candidate.precision ]
  end

  test "Nominatim matches fill only what they are precise enough for" do
    street = { "display_name" => "12, Calle 5, San José, Costa Rica", "lat" => "9.93", "lon" => "-84.08",
               "address" => { "house_number" => "12", "road" => "Calle 5", "city" => "San José", "county" => "Cantón Central", "country_code" => "cr" } }
    city = { "display_name" => "Austin, Travis County, Texas, United States", "lat" => "30.27", "lon" => "-97.74",
             "address" => { "city" => "Austin", "county" => "Travis County", "ISO3166-2-lvl4" => "US-TX", "postcode" => "78701", "country_code" => "us" } }
    candidates = AddressCheck.new({ "town" => "x" }, geocoder: geocoder(nominatim: [ [ street, "address" ], [ city, "town" ] ])).candidates
    assert_equal({ address: "12 Calle 5", town: "San José", parish: "Cantón Central", country: "CR" }, candidates.first.fields)
    assert_equal({ town: "Austin", parish: "Travis", state: "TX", country: "US" }, candidates.second.fields, "no street or ZIP from a city match")
  end

  test "coordinates typed in the address are offered as they are" do
    candidate = AddressCheck.new({ "address" => "30.3965 -89.1361", "state" => "MS", "country" => "US" }, geocoder: geocoder).candidates.sole
    assert_equal [ 30.3965, -89.1361 ], [ candidate.latitude, candidate.longitude ]
    assert_empty candidate.fields
  end
end
