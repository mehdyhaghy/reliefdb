require "test_helper"

# Addresses worldwide: postal codes as written locally, with US ZIPs still held to 5 digits or ZIP+4.
class ShelterAddressTest < ActiveSupport::TestCase
  setup { @shelter = Shelter.order(:id).first }

  def save_with(attributes)
    @shelter.assign_attributes(attributes)
    @shelter.save
  end

  test "a US ZIP keeps its leading zero, and nine digits become ZIP+4" do
    assert save_with(country: "US", state: "MA", zip: "02134")
    assert_equal "02134", @shelter.reload.zip
    assert save_with(zip: "021341234")
    assert_equal "02134-1234", @shelter.reload.zip
  end

  test "a US ZIP must be 5 digits or ZIP+4" do
    assert_not save_with(country: "US", state: "MA", zip: "2134")
    assert_not save_with(country: "US", state: "MA", zip: "SW1A 1AA")
    assert_includes @shelter.errors[:zip], I18n.t("activerecord.errors.models.shelter.attributes.zip.us_zip")
  end

  test "other countries keep their own postal codes" do
    { "GB" => "SW1A 1AA", "CA" => "K1A 0B6", "BR" => "01310-100", "AU" => "3004", "HT" => "HT6110" }.each do |country, code|
      assert save_with(country: country, zip: code.downcase), "#{country} #{code}: #{@shelter.errors.full_messages}"
      assert_equal code, @shelter.reload.zip
    end
    assert_not save_with(country: "GB", zip: "SW1A; DROP")
  end

  test "an odd old ZIP doesn't block editing other fields" do
    @shelter.update_columns(country: "US", state: "MA", zip: "2134")
    assert save_with(name: "Renamed")
  end

  test "the US state still comes from a ZIP, with or without its leading zero" do
    assert_equal "MA", FacilityCleanup.state_for_zip("02134")
    assert_equal "MA", FacilityCleanup.state_for_zip("02134-1234")
    assert_equal "MA", FacilityCleanup.state_for_zip("2134")
    assert_equal "TX", FacilityCleanup.state_for_zip(78701)
    assert_nil FacilityCleanup.state_for_zip("SW1A 1AA")
    assert_nil FacilityCleanup.state_for_zip(nil)
  end

  test "the data quality checks still find US facilities without a ZIP or with a mistyped one" do
    @shelter.update_columns(country: "US", state: "MA", facility_type: 1, zip: nil)
    report = DataQualityReport.new
    assert_includes report.checks.find { |check| check.key == :missing_zip }.records, @shelter
    @shelter.update_columns(zip: "2134")
    assert_includes DataQualityReport.new.checks.find { |check| check.key == :bad_us_zip }.records, @shelter
    @shelter.update_columns(country: "AU", state: nil, zip: "3004")
    assert_not_includes DataQualityReport.new.checks.find { |check| check.key == :bad_us_zip }.records, @shelter
  end

  test "a US ZIP search finds US facilities only" do
    @shelter.update_columns(country: "US", state: "TX", zip: "75008", latitude: 32.95, longitude: -96.89)
    Shelter.order(:id).second.update_columns(country: "FR", state: nil, zip: "75008", latitude: 48.87, longitude: 2.31)
    assert_in_delta 32.95, PlaceLocator.local("75008")[:lat], 0.01
  end

  test "the mailing address shows the postal code as written" do
    @shelter.update_columns(address: "10 Downing St", town: "London", state: nil, zip: "SW1A 2AA", country: "GB")
    assert_includes @shelter.mailing_address_without_name, "London SW1A 2AA"
  end
end
