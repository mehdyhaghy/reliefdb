require "test_helper"

# The map starts on the profile country, else the whole world; the IP country is not used for it.
class VisitorCountryTest < ActionDispatch::IntegrationTest
  setup do
    IpCountryRange.create!(start_ip: "190.202.0.0", end_ip: "190.202.255.255", country: "VE")
    IpCountryRange.create!(start_ip: "2800:3f0::", end_ip: "2800:3f0:ffff:ffff:ffff:ffff:ffff:ffff", country: "AR")
  end

  def map_country(headers = {})
    get "/", headers: headers
    css_select("#map-country option[selected]").first&.[]("value")
  end

  test "ip ranges map addresses to countries and ignore private or invalid ones" do
    assert_equal "VE", IpCountryRange.country_for("190.202.1.1")
    assert_equal "AR", IpCountryRange.country_for("2800:3f0:4001:800::200e")
    assert_nil IpCountryRange.country_for("190.203.0.1")
    assert_nil IpCountryRange.country_for("10.0.0.1")
    assert_nil IpCountryRange.country_for("not an ip")
  end

  test "anonymous visitors start on the whole world, wherever they are" do
    assert_equal "ALL", map_country("REMOTE_ADDR" => "190.202.1.1")
    reset!
    assert_equal "ALL", map_country("REMOTE_ADDR" => "203.0.113.9")
  end

  test "a signed-in user's profile country wins over the IP country" do
    users(:bob).update!(country: "HT")
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }, headers: { "REMOTE_ADDR" => "190.202.1.1" }
    assert_equal "HT", map_country("REMOTE_ADDR" => "190.202.1.1")
    get new_shelter_path
    assert_select "select[name='shelter[country]'] option[selected][value=HT]"
  end

  test "users set their country in preferences" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/user/#{users(:bob).id}/edit"
    assert_select "select[name='user[country]'] option[value='']", text: "Detect from my location"
    post "/user/#{users(:bob).id}/edit", params: { user: { firstname: "Bob", lastname: "Test", country: "ve" } }
    assert_equal "VE", users(:bob).reload.country
  end

  test "a country in the link picks the map's country" do
    get "/", params: { country: "VE" }
    assert_select "#map-country option[selected][value=VE]"
  end

  test "place lookups can be limited to a country" do
    calls = []
    original = PlaceLocator.method(:nominatim)
    PlaceLocator.define_singleton_method(:nominatim) { |query, country = nil| calls << [ query, country ]; { lat: 10.6, lng: -71.6, label: query, zoom: 12 } }
    get "/map/locate", params: { q: "Maracaibo", country: "VE" }
    assert_response :success
    assert_equal [ [ "Maracaibo", "VE" ] ], calls
  ensure
    PlaceLocator.define_singleton_method(:nominatim, original)
  end

  test "country pickers show flags and keep plain names for place lookups" do
    get "/"
    assert_select "#map-country option[value=VE][data-name=Venezuela]", text: "Venezuela \u{1F1FB}\u{1F1EA}"
    assert_select "#map-country option[value=ALL]", text: /Worldwide/
  end

  test "the retired region type is not offered, and type 11 keeps its original label" do
    get "/"
    assert_select "#map-type option", text: "Open Business*"
    assert_select "#map-type option", text: /Unassigned Region/, count: 0
    shelter = shelters(:first_shelter)
    shelter.update_columns(facility_type: 5)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get edit_shelter_path(shelter)
    assert_select "select[name='shelter[facility_type]'] option[selected][value='5']"
    get new_shelter_path
    assert_select "select[name='shelter[facility_type]'] option[value='5']", count: 0
  end

  test "my location is described as a city and country, rounded before lookup" do
    calls = []
    original = PlaceLocator.method(:nominatim_reverse)
    PlaceLocator.define_singleton_method(:nominatim_reverse) { |lat, lng| calls << [ lat, lng ]; { city: "Chicago", state: "IL", country: "US", label: "Chicago, IL" } }
    get "/map/reverse", params: { lat: "41.87812", lng: "-87.62979" }
    assert_response :success
    assert_equal "Chicago, IL", response.parsed_body["label"]
    assert_equal [ [ 41.88, -87.63 ] ], calls
    get "/map/reverse", params: { lat: "999", lng: "0" }
    assert_response :not_found
  ensure
    PlaceLocator.define_singleton_method(:nominatim_reverse, original)
  end
end
