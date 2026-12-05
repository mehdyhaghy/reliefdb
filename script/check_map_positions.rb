# Read-only report: facilities whose map position lies outside their own country (or, in the US,
# outside their own state), which points to a wrong geocode. Country and state outlines are
# bounding boxes from OpenStreetMap Nominatim (one lookup per place, 1 per second, cached 30 days).
#   bin/rails runner script/check_map_positions.rb          # report only
#   FIX=1 bin/rails runner script/check_map_positions.rb    # also re-geocode the automatic placements
# FIX only touches positions found through OpenStreetMap or typed coordinates; Census street matches,
# manual positions and positions from the old app are listed for a person to check.
MARGIN = 0.5 # degrees of slack around each box

@last_lookup = nil
# featureType keeps "New York" and "Washington" to the states, not the cities.
def bounds_for(query, country, feature)
  Rails.cache.fetch([ "map-check-bounds/v2", query, country, feature ], expires_in: 30.days, skip_nil: true) do
    sleep([ 1.1 - (Time.current - @last_lookup), 0 ].max) if @last_lookup
    @last_lookup = Time.current
    uri = URI("#{FacilityGeocoder::NOMINATIM_URL}?#{{ q: query, countrycodes: country.downcase, featureType: feature, format: 'jsonv2', limit: 1 }.to_query}")
    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = "ReliefDB map position check (#{ENV.fetch('PUBLIC_SITE_URL', 'https://reliefdb.org')})"
    attempts = 0
    begin
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 20) { |http| http.request(request) }
    rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET
      attempts += 1
      sleep 5
      retry if attempts < 2
      next nil # left unchecked this time
    end
    box = JSON.parse(response.body).first&.dig("boundingbox") if response.is_a?(Net::HTTPSuccess)
    south, north, west, east = box&.map(&:to_f)
    [ [ south, west ], [ north, east ] ] if box&.size == 4
  end
end

# Countries OpenStreetMap can't give one usable box for: New Zealand crosses the date line
# (main islands, then the Chatham Islands), and Palestine isn't returned as a country.
MANUAL_BOXES = {
  "NZ" => [ [ [ -53.0, 165.0 ], [ -29.0, 180.0 ] ], [ [ -45.0, -180.0 ], [ -43.0, -175.5 ] ] ],
  "PS" => [ [ [ 31.2, 34.2 ], [ 32.6, 35.6 ] ] ]
}.freeze

def inside?(bounds, lat, lng)
  (south, west), (north, east) = bounds
  lat.between?(south - MARGIN, north + MARGIN) && lng.between?(west - MARGIN, east + MARGIN)
end

# Boxes this wide (Russia, Fiji, Kiribati, France with its overseas parts) can't tell inside from outside.
def usable?(bounds)
  (south, west), (north, east) = bounds
  east - west < 120 && north - south < 80
end

mapped = Shelter.unscoped.where.not(latitude: nil).where.not(longitude: nil).where.not(latitude: 0, longitude: 0)
          .where.not("COALESCE(TRIM(country), '') = ''")
flagged = []
unchecked = Hash.new(0)

mapped.group(:country).count.sort_by { |_, n| -n }.each do |country, _|
  code = country.to_s.strip.upcase
  scope = mapped.where(country: country)
  if code == "US"
    scope.group(Arel.sql("UPPER(TRIM(state))")).count.each do |state, _|
      name = Country::US_STATE_NAMES[state.to_s]
      bounds = bounds_for(name, "US", "state") if name
      next unchecked["US state #{state.inspect} (ids #{scope.where('UPPER(TRIM(state)) = ?', state.to_s).pluck(:id).first(5).join(', ')})"] += scope.where("UPPER(TRIM(state)) = ?", state.to_s).count unless bounds
      scope.where("UPPER(TRIM(state)) = ?", state).find_each do |s|
        flagged << [ s, "#{state}, US" ] unless inside?(bounds, s.latitude, s.longitude)
      end
    end
  else
    if (boxes = MANUAL_BOXES[code])
      scope.find_each { |s| flagged << [ s, code ] unless boxes.any? { |box| inside?(box, s.latitude, s.longitude) } }
      next
    end
    name = Country::NAMES[code]
    bounds = bounds_for(name, code, "country") if name
    next unchecked[code.presence || "(blank)"] += scope.count unless bounds && usable?(bounds)
    scope.find_each { |s| flagged << [ s, code ] unless inside?(bounds, s.latitude, s.longitude) }
  end
end

puts "Mapped facilities with a country: #{mapped.count}"
puts "Outside their own #{'country or US state'}: #{flagged.size}"
puts "By how they were placed: #{flagged.group_by { |s, _| [ s.geocode_source, s.geocode_precision ].compact.join('/').presence || 'legacy' }.transform_values(&:size).sort_by { |_, n| -n }.to_h}"
puts "Not checked (no usable outline): #{unchecked.sort_by { |_, n| -n }.to_h}" if unchecked.any?
puts
flagged.sort_by { |s, _| s.id }.each do |s, where|
  puts [ s.id, s.name.to_s.squish.first(55), "says #{where}", "town=#{s.town.to_s.squish.first(30).inspect}",
         "at #{s.latitude.round(3)},#{s.longitude.round(3)}", [ s.geocode_source, s.geocode_precision ].compact.join("/").presence || "legacy",
         "status=#{s.read_attribute(:status)}" ].join(" | ")
end

if ENV["FIX"] == "1"
  to_fix = flagged.map(&:first).select { |s| s.geocode_source.in?(%w[nominatim address_text]) }
  puts "\nRe-geocoding #{to_fix.size} facilities..."
  Shelter.unscoped.where(id: to_fix.map(&:id)).update_all(latitude: nil, longitude: nil, geocoded_at: nil, geocode_source: nil, geocode_precision: nil)
  stats = FacilityGeocoder.new.run(Shelter.unscoped.where(id: to_fix.map(&:id)))
  puts "Done: #{stats.to_h}"
  Rails.cache.delete_matched("map-points/*") rescue nil
  to_fix.each do |old|
    s = Shelter.unscoped.find(old.id)
    puts [ s.id, s.name.to_s.squish.first(45), "#{old.latitude.round(2)},#{old.longitude.round(2)} -> #{s.latitude&.round(2)},#{s.longitude&.round(2)}", s.geocode_precision ].join(" | ")
  end
end
