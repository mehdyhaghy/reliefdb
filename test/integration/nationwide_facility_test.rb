require "test_helper"

# A US facility working across the country with no one state: "Nationwide", no pin (bug bash 261018-011).
class NationwideFacilityTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "the Nationwide box saves a US facility without a state and without a pin" do
    sign_in
    get new_shelter_path
    assert_select "input[type=checkbox][name='shelter[nationwide_choice]']"
    assert_no_enqueued_jobs(only: GeocodeFacilityJob) do
      post shelters_path, params: { shelter: { name: "Roaming Relief", country: "US", state: "", nationwide_choice: "1", facility_type: 2, status: 1 } }
    end
    shelter = Shelter.find_by!(name: "Roaming Relief")
    assert shelter.nationwide?
    assert_nil shelter.latitude
    assert_not_includes FacilityGeocoder.missing, shelter
    get shelter_path(shelter)
    assert_select "figure.facility-location", count: 0
    assert_select "address", text: /Nationwide/
    get edit_shelter_path(shelter)
    assert_select "input[type=checkbox][name='shelter[nationwide_choice]'][checked]"
  end

  test "typing US as the state is Nationwide too; unticking the box clears it" do
    shelter = Shelter.create!(name: "Placed Pantry", town: "Austin", state: "TX", country: "US", facility_type: 2, status: 1, latitude: 30.27, longitude: -97.74)
    shelter.update!(state: "us")
    assert shelter.nationwide?
    assert_nil shelter.reload.latitude
    shelter.update!(nationwide_choice: "0")
    assert_nil shelter.reload.state
    assert_raises(ActiveRecord::RecordInvalid) { Shelter.create!(name: "Bad State", country: "US", state: "ZZ") }
  end
end
