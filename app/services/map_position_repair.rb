# Finds and fixes facility map positions that are outside the facility's own state or country:
#   * latitude and longitude swapped (Haiti hospitals typed "-73.09 18.44"): swapped back;
#   * a wrong state field, when the ZIP code and the position agree on another state: state corrected;
#   * facility 6915 (Petit-Goâve), whose typed longitude is -145.7: longitude set to Petit-Goâve's;
#   * anything else outside its state or country, such as facilities without a real city that an old
#     lookup put on a town elsewhere ("LA" read as Los Angeles): position cleared and looked up again.
# Dry run unless apply: true. Each change is written to the facility's history.
class MapPositionRepair
  # Towns an old geocoder gave facilities whose city was blank, "Statewide" or "Various".
  JUNK_POINTS = {
    "Los Angeles" => [ 34.0522, -118.2434 ], "Milwaukee" => [ 43.0476, -87.9149 ], "Milwaukee, south" => [ 43.0329, -87.9062 ],
    "Kent, WA" => [ 47.3916, -122.2300 ], "Lake Stevens, WA" => [ 47.9777, -122.1150 ], "Oklahoma City" => [ 35.4704, -97.5410 ]
  }.freeze
  JUNK_POINT_RADIUS = 0.002
  # Hand-checked: typed as "18.4323 -145.708933"; Petit-Goâve is at about 18.43, -72.87.
  HAND_FIXES = [ { id: 6915, country: "HT", from: [ 18.4323, -145.708933 ], to: [ 18.4323, -72.8669 ], why: "longitude typed as -145.7; set to Petit-Goâve's" } ].freeze

  Change = Struct.new(:shelter, :action, :reason, :from, :to, keyword_init: true)
  Result = Struct.new(:changes, :geocode_stats, :skipped, keyword_init: true)
  ACTIONS = { swap: "swap latitude and longitude", state: "correct state", hand: "set position", clear: "clear and look up again" }.freeze

  # only: facility ids to limit the check and the fixes to (ONLY=1,2 on the rake task).
  def initialize(apply: false, user: nil, geocode: true, geocoder: nil, logger: Logger.new(nil), only: nil)
    @only = Array(only).map(&:to_i).presence
    @apply = apply
    @user = user
    @geocode = geocode
    @geocoder = geocoder
    @logger = logger
  end

  # Current problems, one Change per facility; writes nothing.
  def changes
    scope = Shelter.where.not(latitude: nil).where.not(longitude: nil).order(:id)
    scope = scope.where(id: @only) if @only
    scope.filter_map { |shelter| diagnose(shelter) }
  end

  def run
    planned = changes
    result = Result.new(changes: planned, geocode_stats: {}, skipped: [])
    return result unless @apply
    raise ArgumentError, "a user is needed to record the facility history" unless @user
    cleared = []
    planned.each do |change|
      # Apply only if the facility still has the problem that was found.
      current = diagnose(change.shelter.reload)
      unless current && current.action == change.action && current.to == change.to
        result.skipped << change
        next
      end
      apply(current)
      cleared << current.shelter.id if current.action == :clear
    end
    result.geocode_stats = relocate(cleared) if @geocode && cleared.any?
    result
  end

  def diagnose(shelter)
    lat, lng = shelter.latitude.to_f, shelter.longitude.to_f
    return if lat.zero? && lng.zero? # no position yet
    if (fix = hand_fix(shelter))
      return change(shelter, :hand, fix[:why], fix[:to])
    end
    return clear(shelter, "not a valid position") unless MapRegions.valid?(lat, lng)
    box = MapRegions.box_for(shelter)
    region = MapRegions.country_code(shelter) == "US" ? MapRegions.state_code(shelter) : MapRegions.country_code(shelter)
    if box && !MapRegions.inside?(box, lat, lng)
      return change(shelter, :swap, "latitude and longitude swapped", [ lng, lat ]) if MapRegions.inside?(box, lng, lat)
      if (state = zip_state(shelter, lat, lng))
        return change(shelter, :state, "ZIP #{zip(shelter)} and the map position are in #{state}", state)
      end
      point = junk_point(lat, lng)
      clear(shelter, "outside #{region}#{" (at #{point}, from an old lookup without a city)" if point}")
    end
  end

  private

  def change(shelter, action, reason, to)
    Change.new(shelter: shelter, action: action, reason: reason, from: [ shelter.latitude, shelter.longitude ], to: to)
  end

  def clear(shelter, reason) = change(shelter, :clear, reason, nil)

  def hand_fix(shelter)
    HAND_FIXES.find do |fix|
      fix[:id] == shelter.id && shelter.country.to_s.upcase == fix[:country] &&
        (shelter.latitude.to_f - fix[:from][0]).abs < 0.0001 && (shelter.longitude.to_f - fix[:from][1]).abs < 0.0001
    end
  end

  # The other state that both the ZIP code and the position point to; only for facilities with a real
  # city (without one, the position came from a lookup of the wrong place and proves nothing).
  def zip_state(shelter, lat, lng)
    return unless MapRegions.country_code(shelter) == "US" && FacilityGeocoder.real_town(shelter.town) && !junk_point(lat, lng)
    state = FacilityCleanup.state_for_zip(shelter.zip)
    state if state && state != MapRegions.state_code(shelter) && MapRegions.inside?(MapRegions::STATE_BOXES[state], lat, lng)
  end

  def junk_point(lat, lng)
    JUNK_POINTS.find { |_, (plat, plng)| (lat - plat).abs < JUNK_POINT_RADIUS && (lng - plng).abs < JUNK_POINT_RADIUS }&.first
  end

  def zip(shelter) = shelter.zip

  def apply(change)
    shelter = change.shelter
    lat, lng = change.from
    case change.action
    when :swap
      shelter.update_columns(latitude: change.to[0], longitude: change.to[1])
      note(shelter, "latitude and longitude were swapped", latitude: [ lat, change.to[0] ], longitude: [ lng, change.to[1] ])
    when :hand
      shelter.update_columns(latitude: change.to[0], longitude: change.to[1], geocoded_at: Time.current, geocode_source: "manual", geocode_precision: "town", geocode_status: nil)
      note(shelter, change.reason, latitude: [ lat, change.to[0] ], longitude: [ lng, change.to[1] ])
    when :state
      before = shelter.state
      shelter.update_columns(state: change.to)
      note(shelter, change.reason, state: [ before, change.to ])
    when :clear
      shelter.update_columns(latitude: nil, longitude: nil, geocoded_at: nil, geocode_source: nil, geocode_precision: nil)
      note(shelter, "#{change.reason}; cleared to look it up again", latitude: [ lat, nil ], longitude: [ lng, nil ])
    end
  end

  # Looks the cleared facilities up again (Nominatim at one request a second) and records where they went.
  def relocate(ids)
    geocoder = @geocoder || FacilityGeocoder.new(logger: @logger)
    stats = geocoder.run(Shelter.where(id: ids))
    Shelter.where(id: ids).where.not(latitude: nil).find_each do |shelter|
      note(shelter, "looked up again, placed at its #{shelter.geocode_precision == 'region' ? 'state or country' : shelter.geocode_precision}",
           latitude: [ nil, shelter.latitude ], longitude: [ nil, shelter.longitude ])
    end
    stats
  end

  def note(shelter, reason, fields)
    lines = fields.map do |field, (before, after)|
      "<b>#{ERB::Util.html_escape(Shelter.human_attribute_name(field))}:</b> #{value(before)} → #{value(after)}"
    end
    shelter.record_change([ "<b>Map position check:</b> #{ERB::Util.html_escape(reason)}", *lines ].join("<br>"), @user)
  end

  def value(value) = value.nil? ? "(blank)" : ERB::Util.html_escape(value.to_s)
end
