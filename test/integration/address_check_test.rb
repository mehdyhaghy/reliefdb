require "test_helper"

class AddressCheckIntegrationTest < ActionDispatch::IntegrationTest
  test "editors get matches for the typed address; visitors can't use it" do
    get check_address_shelters_path, params: { town: "Austin", state: "TX" }
    assert_response :redirect

    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    match = AddressCheck::Candidate.new(label: "Austin, TX", latitude: 30.27, longitude: -97.74, source: "nominatim", precision: "town", fields: { town: "Austin" })
    received = nil
    fake = Struct.new(:candidates).new([ match ])
    original = AddressCheck.method(:new)
    AddressCheck.define_singleton_method(:new) { |attributes, **| received = attributes.to_h; fake }
    begin
      get check_address_shelters_path, params: { town: "Austin", state: "TX", country: "US", name: "not passed on" }
    ensure
      AddressCheck.singleton_class.send(:remove_method, :new)
    end
    assert_equal({ "town" => "Austin", "state" => "TX", "country" => "US" }, received)
    assert_equal original.owner, AddressCheck.method(:new).owner
    assert_response :success
    assert_equal "Austin, TX", response.parsed_body["candidates"].sole["label"]
  end

  test "a picked place keeps its source and precision; a dragged pin is manual" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    shelter = shelters(:first_shelter)
    patch shelter_path(shelter), params: { shelter: { town: "Austin", state: "TX", country: "US", latitude: "30.27", longitude: "-97.74",
                                                      position_source: "nominatim", position_precision: "town" } }
    shelter.reload
    assert_equal [ "nominatim", "town", 30.27 ], [ shelter.geocode_source, shelter.geocode_precision, shelter.latitude ]

    patch shelter_path(shelter), params: { shelter: { latitude: "30.28", longitude: "-97.75", position_source: "bogus", position_precision: "town" } }
    assert_equal %w[manual exact], shelter.reload.values_at(:geocode_source, :geocode_precision)
  end
end
