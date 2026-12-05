require "test_helper"

# Public JSON search used by agents and the WebMCP tools.
class PublicApiTest < ActionDispatch::IntegrationTest
  setup do
    @near, @far = Shelter.order(:id).first(2)
    @near.update_columns(latitude: 30.27, longitude: -97.74, status: 1, facility_type: 1, main_phone: "512-555-0100",
                         hours: "9-5", town: "Austin", state: "TX", country: "US", zip: 78701)
    @far.update_columns(latitude: 32.78, longitude: -96.80, status: 1, facility_type: 1, town: "Dallas", state: "TX", country: "US")
    @water = Item.create!(name: "Zebrawater, Bottled (API test)")
    Surplus.create!(shelter: @far, item: @water, surplus_individual: 40)
    Surplus.create!(shelter: @near, item: @water)
  end

  def json(path, params = {})
    get path, params: params
    response.parsed_body
  end

  test "availability finds who has a need, nearest first, with public contact details and a donation link" do
    body = json("/api/availability", need: "zebrawater", near: "Austin, TX")
    assert_response :success
    names = body["results"].map { |result| result["facility"]["name"] }
    assert_equal [ @near.name, @far.name ], names.first(2)
    first = body["results"].first
    assert_equal "512-555-0100", first["facility"]["phone"]
    assert_equal "http://www.example.com/shelters/#{@near.id}", first["facility"]["url"]
    assert_operator body["results"].second["facility"]["distance_miles"], :>, 100
    assert_in_delta body["results"].second["facility"]["distance_miles"] * 1.609344, body["results"].second["facility"]["distance_km"], 0.2
    assert_equal "40", body["results"].second["quantity"]
    assert_match %r{/about/donate\z}, body["support"]["donate_url"]
  end

  test "facility search returns what the public page shows, including needs and availability" do
    body = json("/api/facilities", q: @near.name, lat: 30.27, lng: -97.74)
    result = body["results"].first
    assert_equal @near.name, result["name"]
    assert_equal "9-5", result["hours"]
    assert_includes result["available"].map { |item| item["item"] }, @water.name
  end

  test "closed, private, internal and archived facilities and internal items are left out" do
    @far.update_columns(status: 3)
    assert_not_includes json("/api/availability", need: "zebrawater")["results"].map { |r| r["facility"]["name"] }, @far.name
    @near.update_columns(facility_type: 13)
    assert_empty json("/api/availability", need: "zebrawater")["results"]
    @near.update_columns(facility_type: 1)
    @near.archive!(nil)
    assert_empty json("/api/facilities", q: @near.name)["results"]
  end

  test "bad input gives a clear error" do
    json("/api/availability")
    assert_response :unprocessable_entity
    json("/api/facilities", type: "Spaceport")
    assert_response :unprocessable_entity
    assert_includes response.parsed_body["types"], "Shelter"
  end

  test "pages load the WebMCP tools script and the origin trial token when configured" do
    get "/"
    assert_match "webmcp_tools", response.body
    assert_select "meta[http-equiv=origin-trial]", count: 0
    ENV["WEBMCP_ORIGIN_TRIAL_TOKEN"] = "test-token"
    get "/"
    assert_select "meta[http-equiv=origin-trial][content=test-token]"
  ensure
    ENV.delete("WEBMCP_ORIGIN_TRIAL_TOKEN")
  end

  test "a facility from a search can be opened in full by its id" do
    network = Campaign.create!(name: "Austin Mutual Aid", network: true)
    network.memberships.create!(shelter: @near, notes: "since 2020")
    Campaign.create!(name: "Hidden", editors_only: true).memberships.create!(shelter: @near)
    id = json("/api/facilities", q: @near.name)["results"].first["id"]
    assert_equal @near.id, id

    body = json("/api/facilities/#{id}")
    assert_response :success
    assert_equal [ @near.name, "512-555-0100" ], body["result"].values_at("name", "phone")
    assert_includes body["result"]["available"].map { |item| item["item"] }, "Zebrawater, Bottled (API test)"
    assert_equal [ { "name" => "Austin Mutual Aid", "kind" => "network", "url" => "http://www.example.com/campaigns/austin-mutual-aid", "notes" => "since 2020" } ],
                 body["result"]["campaigns"]
    assert body["notice"].present?
    location = body["result"]["location"]
    assert_equal "http://www.example.com/map?facility=#{@near.id}&lat=30.27&lng=-97.74&zoom=16", location["map_url"]
    assert_equal "https://www.google.com/maps/search/?api=1&query=30.27,-97.74", location["google_maps_url"]
    assert_includes location["openstreetmap_url"], "mlat=30.27&mlon=-97.74"

    @far.update_columns(status: Shelter::CLOSED)
    get "/api/facilities/#{@far.id}"
    assert_response :not_found
    get "/api/facilities/999999999"
    assert_response :not_found
  end
end
