require "test_helper"

class ShelterGeocodingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @shelter = Shelter.first.tap { |s| s.update_columns(latitude: 30.3, longitude: -89.3, geocode_source: "census") } }

  test "changing the address clears stale coordinates and queues geocoding" do
    assert_enqueued_with(job: GeocodeFacilityJob, args: [ @shelter.id ]) do
      @shelter.update!(address: "100 New Street", town: "Gulfport")
    end
    assert_nil @shelter.reload.latitude
    assert_nil @shelter.geocode_source
  end

  test "edits that do not touch the address keep coordinates" do
    assert_no_enqueued_jobs(only: GeocodeFacilityJob) { @shelter.update!(hours: "9-5") }
    assert_in_delta 30.3, @shelter.reload.latitude
  end

  test "coordinates entered by an editor are kept and marked manual" do
    assert_no_enqueued_jobs(only: GeocodeFacilityJob) do
      @shelter.update!(address: "1 Corrected Rd", latitude: 30.5, longitude: -89.5)
    end
    @shelter.reload
    assert_in_delta 30.5, @shelter.latitude
    assert_equal "manual", @shelter.geocode_source
  end
end
