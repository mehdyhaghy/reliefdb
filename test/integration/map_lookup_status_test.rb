require "test_helper"

# The map lookup after a save shows on the facility page: a moving bar while it runs, then a green
# check or a red failure with "Try again" (bug bash 261019-009).
class MapLookupStatusTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup { @shelter = Shelter.create!(name: "Gulf Pantry", town: "Gulfport", state: "MS", country: "US", facility_type: 2, status: 1) }

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "saving a new address shows the lookup running until it is done" do
    sign_in
    patch shelter_path(@shelter), params: { shelter: { address: "100 Main St" } }
    assert_equal "pending", @shelter.reload.geocode_status
    get shelter_path(@shelter)
    assert_select ".map-lookup[data-controller=map-lookup]", text: /Placing on the map/
    get map_status_shelter_path(@shelter)
    assert_equal({ "state" => "pending" }, response.parsed_body)

    @shelter.update_columns(latitude: 30.37, longitude: -89.09, geocode_status: nil)
    get map_status_shelter_path(@shelter)
    assert_equal "placed", response.parsed_body["state"]
    get shelter_path(@shelter, placed: 1)
    assert_select ".map-lookup", count: 0
    assert_select "#toast-notification", text: /Placed on the map/
  end

  test "a failed lookup says so, and Try again looks it up again" do
    @shelter.update_columns(geocode_status: "failed")
    sign_in
    get shelter_path(@shelter)
    assert_select ".map-lookup-failed", text: /map service didn't answer/
    assert_enqueued_with(job: GeocodeFacilityJob, args: [ @shelter.id ]) { post relocate_shelter_path(@shelter) }
    assert_equal "pending", @shelter.reload.geocode_status
  end

  test "a lookup lost to a restart counts as failed" do
    @shelter.update_columns(geocode_status: "pending", geocoded_at: 1.hour.ago)
    assert_equal "failed", @shelter.reload.map_lookup_state
  end

  test "Try again on a facility last edited long ago shows the lookup running" do
    @shelter.update_columns(geocode_status: "failed", updated_at: 10.years.ago)
    sign_in
    post relocate_shelter_path(@shelter)
    follow_redirect!
    assert_select ".map-lookup[data-controller=map-lookup]"
  end

  test "visitors see no lookup status and cannot ask for it" do
    @shelter.update_columns(geocode_status: "not_found")
    get shelter_path(@shelter)
    assert_select ".map-lookup", count: 0
    get map_status_shelter_path(@shelter)
    assert_not_equal 200, response.status
    assert_no_enqueued_jobs { post relocate_shelter_path(@shelter) }
  end
end
