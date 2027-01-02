require "test_helper"

class MapTest < ActionDispatch::IntegrationTest
  setup do
    @open, @closed = Shelter.order(:id).first(2)
    @open.update_columns(latitude: 30.31, longitude: -89.33, status: 1, facility_type: 1, town: "Waveland", state: "MS", zip: 39576)
    @closed.update_columns(latitude: 30.40, longitude: -89.10, status: 3, facility_type: 1)
  end

  def points(params = {})
    get "/map/facilities", params: params
    assert_response :success
    response.parsed_body["ids"]
  end

  test "map page renders with Leaflet assets and navigation link" do
    get "/map"
    assert_response :success
    assert_select "[data-controller='facility-map']"
    assert_select "script[src*='leaflet']", 1
    assert_select "script[src*='supercluster']", 1
    assert_select "a.main-nav-link[href='/'][aria-current=page]", "Home"
  end

  test "the full map gets the street map's look and worker, and the page's language chooses the names" do
    get "/es"
    assert_select "html[lang=?]", "es-419"
    assets = JSON.parse(css_select("#street-map-assets").first.text)
    assert_match %r{\A/assets/maplibre-gl/maplibre-gl-worker-}, assets["worker"]
    style = JSON.parse(Rails.root.join("app/assets/maps/street-map.json").read)
    assert_match %r{\A/assets/street-map-}, assets["style"]
    assert_equal [ "https://vector.openstreetmap.org/shortbread_v1/{z}/{x}/{y}.mvt" ], style["sources"].values.first["tiles"]
    # street_map.js replaces these "coalesce" names with the page's language.
    country = style["layers"].find { |layer| layer["id"] == "label-boundary-country-large" }
    assert_equal [ "coalesce", [ "get", "name_en" ], [ "get", "name" ] ], country["layout"]["text-field"]
    # Nothing is asked from any other server: no fonts or icons to download.
    assert_nil style["glyphs"]
    assert_nil style["sprite"]
  end

  test "closed facilities are left out, and only admins can include them" do
    ids = points
    assert_includes ids, @open.id
    assert_not_includes ids, @closed.id
    assert_not_includes points(closed: "1"), @closed.id
    get "/map"
    assert_select "input[name=closed]", count: 0

    users(:bob).update!(priv_admin: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    assert_includes points(closed: "1"), @closed.id
    get "/map"
    assert_select "input[name=closed]", count: 1
  end

  test "private household facilities are not on the public map" do
    @open.update_columns(facility_type: 13)
    assert_not_includes points, @open.id
  end

  test "search matches facilities by available item name" do
    item = Item.first
    Surplus.create!(shelter: @open, item: item, surplus_individual: 4)
    assert_includes points(q: item.name.first(5)), @open.id
    assert_empty points(q: "no-such-facility-or-item-xyz")
  end

  test "points come as compact arrays; names come from details, with the same privacy" do
    get "/map/facilities"
    body = response.parsed_body
    index = body["ids"].index(@open.id)
    assert_in_delta 30.31, body["lat"][index], 0.001
    assert_equal 1, body["type"][index]
    assert_nil body["names"]
    etag = response.headers["ETag"]
    get "/map/facilities", headers: { "If-None-Match" => etag }
    assert_response :not_modified
    get "/map/details", params: { ids: "#{@open.id},#{@closed.id}" }
    assert_equal [ @open.name.strip, "Waveland", "MS" ], response.parsed_body[@open.id.to_s]
    assert_nil response.parsed_body[@closed.id.to_s]
  end

  test "locate resolves a town from facility data and rejects blank input" do
    get "/map/locate", params: { q: "Waveland, MS" }
    assert_response :success
    assert_in_delta 30.31, response.parsed_body["lat"], 0.01
    get "/map/locate", params: { q: "39576" }
    assert_in_delta(-89.33, response.parsed_body["lng"], 0.01)
    get "/map/locate", params: { q: " " }
    assert_response :unprocessable_entity
  end

  test "facility page shows a location map" do
    get "/shelters/#{@open.id}"
    assert_select "[data-controller='location-map'][data-location-map-lat-value='30.31']"
  end

  test "the lists show a small map of their facilities, asked with the list's own filters" do
    ma, ca, np = [ [ "MA", "US", 42.3, -71.1 ], [ "CA", "US", 34.0, -118.2 ], [ nil, "NP", 27.7, 85.3 ] ].map do |state, country, lat, lng|
      Shelter.create!(name: "Pantry #{country} #{state}", town: "Town", state: state, country: country, status: 1, facility_type: 1).tap do |shelter|
        shelter.update_columns(latitude: lat, longitude: lng)
      end
    end
    get "/facilities/list"
    assert_select ".list-map[data-controller=list-map][data-list-map-points-url-value='/map/facilities']"
    get "/conditions/list"
    assert_select ".list-map[data-controller=list-map]"
    state = { "shelters.state" => { "filterType" => "text", "type" => "equals", "filter" => "MA" } }.to_json
    assert_no_difference("SearchTerm.count") do
      get "/map/facilities", params: { from_list: 1, grid_filters: state, q: "" }
    end
    assert_equal [ ma.id ], response.parsed_body["ids"] & [ ma.id, ca.id, np.id ]
    country = { "shelters.country" => { "filterType" => "text", "type" => "equals", "filter" => "NP" } }.to_json
    get "/map/facilities", params: { from_list: 1, grid_filters: country }
    assert_equal [ np.id ], response.parsed_body["ids"]
    get "/map", params: { from_list: 1, grid_filters: country }
    assert_redirected_to "/map?country=NP"
  end

  test "the small map over My facilities shows only the user's own" do
    mine, other = Shelter.order(:id).first(2)
    [ mine, other ].each { |s| s.update_columns(latitude: 42.3, longitude: -71.1, status: 1, facility_type: 1) }
    users(:bob).update_columns(priv_admin: false)
    users(:bob).shelters << mine
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/map/facilities", params: { from_list: 1, show_only_my: 1 }
    assert_equal [ mine.id ], response.parsed_body["ids"]
    get "/facilities/list", params: { show_only_my: 1 }
    assert_select "h1", "My facilities"
  end
end
