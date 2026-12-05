require "test_helper"
require "rake"

class MapPositionRepairTest < ActiveSupport::TestCase
  setup do
    @admin = users(:bob)
    # Fixture facilities have no position; these are the problems the data check found.
    @swapped = facility(5273, "Miragoane Hospital", country: "HT", town: "Miragoane", latitude: -73.095222, longitude: 18.442638)
    @wrong_state = facility(3235, "Food Bank of Iowa", country: "US", state: "IA", town: "Des Moines", zip: 98198,
                            latitude: 47.402904, longitude: -122.322084, geocode_source: "census", geocode_precision: "address_approx")
    @los_angeles = facility(216, "Young Lawyers", country: "US", state: "LA", town: "", latitude: 34.0522185, longitude: -118.2433953,
                            geocode_source: "nominatim", geocode_precision: "town")
    # ZIP is in California, but without a city the position came from reading "LA" as Los Angeles.
    @davis = facility(5822, "UC Davis team, onsite in LA", country: "US", state: "LA", town: "", zip: 95616,
                      latitude: 34.0522185, longitude: -118.2433953, geocode_source: "nominatim", geocode_precision: "town")
    @statewide = facility(4150, "Red River Flood Blog", country: "US", state: "ND", town: "Statewide", latitude: 35.4704491, longitude: -97.5409814)
    @petit_goave = facility(6915, "Bon Berger", country: "HT", town: "Petit Goave", latitude: 18.4323, longitude: -145.708933,
                            address: "18.4323 -145.708933\n12eme des Fouques")
    @fine = facility(10, "New Orleans Mission", country: "US", state: "LA", town: "New Orleans", latitude: 29.95, longitude: -90.07)
    @no_town_in_state = facility(11, "Statewide Hotline", country: "US", state: "MA", town: "", latitude: 42.37888, longitude: -72.03237)
  end

  def facility(id, name, **attributes)
    Shelter.new(id: id, name: name, **attributes).tap { |shelter| shelter.save!(validate: false) }
  end

  def stub_geocoder
    geocoder = FacilityGeocoder.new(logger: Logger.new(nil), nominatim_interval: 0)
    looked_up = []
    geocoder.define_singleton_method(:run) do |scope|
      scope.each do |shelter|
        looked_up << shelter.id
        box = MapRegions.box_for(shelter)
        shelter.update_columns(latitude: (box[0] + box[1]) / 2, longitude: (box[2] + box[3]) / 2, geocode_source: "nominatim", geocode_precision: "region")
      end
      { "nominatim" => looked_up.size }
    end
    [ geocoder, looked_up ]
  end

  def positions = Shelter.order(:id).pluck(:id, :state, :latitude, :longitude)

  test "finds the problems and plans a fix for each" do
    plan = MapPositionRepair.new.changes.to_h { |change| [ change.shelter.id, [ change.action, change.to ] ] }
    assert_equal [ :swap, [ 18.442638, -73.095222 ] ], plan[5273]
    assert_equal [ :state, "WA" ], plan[3235]
    assert_equal [ :hand, [ 18.4323, -72.8669 ] ], plan[6915]
    assert_equal [ :clear, nil ], plan[216]
    assert_equal [ :clear, nil ], plan[5822]
    assert_equal [ :clear, nil ], plan[4150]
    assert_nil plan[10]
    assert_nil plan[11]
  end

  test "a dry run changes nothing" do
    before = positions
    histories = History.count
    result = MapPositionRepair.new(apply: false, user: @admin).run
    assert_equal 6, result.changes.size
    assert_equal before, positions
    assert_equal histories, History.count
  end

  test "apply swaps, corrects the state, fixes Petit-Goâve and looks the rest up again, with history" do
    geocoder, looked_up = stub_geocoder
    result = MapPositionRepair.new(apply: true, user: @admin, geocoder: geocoder).run
    assert_empty result.skipped
    assert_equal [ 18.442638, -73.095222 ], @swapped.reload.values_at(:latitude, :longitude)
    assert_equal [ "WA", 47.402904 ], @wrong_state.reload.values_at(:state, :latitude)
    assert_equal [ 18.4323, -72.8669, "town" ], @petit_goave.reload.values_at(:latitude, :longitude, :geocode_precision)
    assert_equal [ 216, 4150, 5822 ], looked_up.sort
    [ @los_angeles, @davis ].each { |shelter| assert MapRegions.inside?(MapRegions::STATE_BOXES["LA"], shelter.reload.latitude, shelter.longitude) }
    assert MapRegions.inside?(MapRegions::STATE_BOXES["ND"], @statewide.reload.latitude, @statewide.longitude)
    assert_equal [ 29.95, -90.07 ], @fine.reload.values_at(:latitude, :longitude)
    assert_empty MapPositionRepair.new.changes

    notes = History.where(objtype: "Shelter").order(:id).pluck(:objid, :update_desc, :updated_by_id)
    assert notes.all? { |_, _, user| user == @admin.id }
    assert_includes notes.select { _1[0] == 3235 }.map(&:second).join, "<b>State:</b> IA → WA"
    assert_includes notes.select { _1[0] == 5273 }.map(&:second).join, "latitude and longitude were swapped"
    los_angeles = notes.select { _1[0] == 216 }.map(&:second)
    assert_equal 2, los_angeles.size
    assert_match "cleared to look it up again", los_angeles.first
    assert_match "looked up again", los_angeles.last
  end

  test "a facility changed since the check is left alone" do
    repair = MapPositionRepair.new(apply: true, user: @admin, geocode: false)
    planned = repair.changes
    repair.define_singleton_method(:changes) { planned }
    Shelter.where(id: 5273).update_all(latitude: 18.44, longitude: -73.09)
    Shelter.where(id: 6915).update_all(longitude: -72.9)
    result = repair.run
    assert_equal [ 5273, 6915 ], result.skipped.map { _1.shelter.id }.sort
    assert_equal [ 18.44, -72.9 ], [ @swapped.reload.latitude, @petit_goave.reload.longitude ]
    assert_nil @statewide.reload.latitude
  end

  test "the tasks print the plan and the report without saving" do
    Rails.application.load_tasks unless Rake::Task.task_defined?("map_positions:fix")
    out, = capture_io { Rake::Task["map_positions:fix"].execute }
    assert_match "Dry run", out
    assert_match "#5273 Miragoane Hospital (Miragoane, HT) at -73.095222,18.442638: swap latitude and longitude → 18.442638,-73.095222", out
    assert_match "clear and look up again: 3", out
    out, err = capture_io { Rake::Task["map_positions:report"].execute }
    assert_match "Map position problems: 6", err
    assert_equal 7, CSV.parse(out).size
    assert_equal [ -73.095222, "IA" ], [ @swapped.reload.latitude, @wrong_state.reload.state ]
  end

  test "apply needs a user for the history" do
    assert_raises(ArgumentError) { MapPositionRepair.new(apply: true).run }
  end

  test "only: limits the check and the fixes to the given facilities" do
    shelters = Shelter.order(:id).first(2)
    shelters.each { |s| s.update_columns(state: "IA", zip: 98198, town: "Des Moines", country: "US", latitude: 47.40, longitude: -122.32) }
    assert_equal 2, MapPositionRepair.new.changes.count { |c| shelters.map(&:id).include?(c.shelter.id) }
    assert_equal [ shelters.first.id ], MapPositionRepair.new(only: [ shelters.first.id ]).changes.map { _1.shelter.id }
  end
end
