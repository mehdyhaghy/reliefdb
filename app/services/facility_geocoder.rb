require "csv"
require "net/http"

# Fills in facility coordinates from free sources:
#   1. coordinates typed into the address text ("18.56 -72.14");
#   2. US Census Bureau batch geocoder for US street addresses (public domain results);
#   3. OpenStreetMap Nominatim (ODbL data; at most one request per second) for the rest,
#      falling back to the town, then the state or country, when the full address is not found.
# Facilities without a real city ("Statewide", "Various", blank) go straight to their state or country,
# and no position outside the facility's state or country is ever saved.
class FacilityGeocoder
  US_STATES = Country::US_STATES
  CENSUS_URL = URI("https://geocoding.geo.census.gov/geocoder/locations/addressbatch")
  NOMINATIM_URL = "https://nominatim.openstreetmap.org/search"
  COORDINATES = /(-?\d{1,2}\.\d{3,})[\s,;]+(-?\d{1,3}\.\d{3,})/
  TOWN_TYPES = %w[city town village hamlet municipality suburb neighbourhood quarter county state administrative].freeze
  # City fields that name no place: geocoding them finds a random town ("Various" in Kent, WA).
  NO_TOWN = %r{\A[^[:alnum:]]*(state\s*-?\s*wide|country\s*-?\s*wide|nation\s*-?\s*wide|world\s*-?\s*wide|various|all|n\s*/?\s*a|none|unknown|index|
               tbd|multiple|several|everywhere|any|online)?[^[:alnum:]]*\z}xi

  Result = Struct.new(:latitude, :longitude, :source, :precision)

  def initialize(logger: Rails.logger, nominatim_interval: 1.1)
    @logger = logger
    @nominatim_interval = nominatim_interval
    @nominatim_cache = {}
    @last_nominatim_at = nil
  end

  # Nationwide US facilities have no pin (bug bash 261018-011).
  def self.missing
    Shelter.where("latitude IS NULL OR longitude IS NULL OR (latitude = 0 AND longitude = 0)")
           .where("NOT (COALESCE(country, '') = 'US' AND COALESCE(state, '') = ?)", Shelter::NATIONWIDE)
  end

  # Geocodes every facility without coordinates; returns counts per source.
  def run(scope = self.class.missing)
    stats = Hash.new(0)
    pending = []
    scope.find_each do |shelter|
      if (result = embedded(shelter))
        save(shelter, result, stats)
      else
        pending << shelter
      end
    end
    us, other = pending.partition { |shelter| us_street(shelter) }
    us.each_slice(1000) { |batch| census_batch(batch).each { |shelter, result| save(shelter, result, stats) } }
    unmatched = us.reject { |shelter| shelter.latitude.present? } + other
    unmatched.each do |shelter|
      @lookup_failed = false
      if (result = nominatim(shelter))
        save(shelter, result, stats)
      else
        # The facility page tells its editors, who can try again or fix the address (bug bash 261019-009).
        shelter.update_columns(geocode_status: @lookup_failed ? "failed" : "not_found")
        stats[@lookup_failed ? :failed : :not_found] += 1
      end
    end
    stats
  end

  def embedded(shelter)
    return unless (match = shelter.address.to_s.match(COORDINATES))
    lat, lng = match.captures.map(&:to_f)
    # Typed as "longitude latitude": no facility is in Antarctica.
    lat, lng = lng, lat if lat < -60 && lng.abs <= 90
    # Typed the other way round, or a typo ("18.43 -145.70" for Haiti): try swapped, else geocode the address.
    lat, lng = lng, lat if !MapRegions.plausible?(shelter, lat, lng) && MapRegions.plausible?(shelter, lng, lat)
    Result.new(lat, lng, "address_text", "exact") if MapRegions.plausible?(shelter, lat, lng)
  end

  # The city, unless the field is blank or a placeholder such as "Statewide" or "Various".
  def self.real_town(value)
    value.to_s.strip.presence unless value.to_s.match?(NO_TOWN)
  end

  def us_street(shelter)
    return unless US_STATES.include?(state_code(shelter)) && town(shelter)
    address_lines(shelter).find { |line| line.match?(/\A\d+[A-Za-z]?\s+\S/) && !line.match?(/\bP\.?\s*O\.?\s*Box\b/i) }
  end

  def census_batch(shelters)
    csv = CSV.generate do |rows|
      shelters.each { |shelter| rows << [ shelter.id, us_street(shelter), town(shelter), state_code(shelter), zip(shelter) ] }
    end
    request = Net::HTTP::Post.new(CENSUS_URL)
    request.set_form([ [ "addressFile", StringIO.new(csv), { filename: "addresses.csv", content_type: "text/csv" } ],
                      [ "benchmark", "Public_AR_Current" ] ], "multipart/form-data")
    response = Net::HTTP.start(CENSUS_URL.host, CENSUS_URL.port, use_ssl: true, read_timeout: 600) { |http| http.request(request) }
    raise "Census geocoder HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    by_id = shelters.index_by(&:id)
    CSV.parse(response.body.force_encoding("UTF-8"), liberal_parsing: true).filter_map do |row|
      next unless row[2] == "Match" && (shelter = by_id[row[0].to_i]) && row[5].present?
      lng, lat = row[5].split(",").map(&:to_f)
      [ shelter, Result.new(lat, lng, "census", row[3] == "Exact" ? "address" : "address_approx") ] if MapRegions.plausible?(shelter, lat, lng)
    end
  rescue StandardError => e
    @logger.warn("Census batch failed: #{e.message}")
    []
  end

  def nominatim(shelter)
    country = country_code(shelter)
    nominatim_queries(shelter, country).each do |query, precision, feature|
      next unless (hit = feature ? nominatim_search(query, country, feature) : nominatim_search(query, country))
      lat, lng = hit["lat"].to_f, hit["lon"].to_f
      next unless MapRegions.plausible?(shelter, lat, lng) && in_state?(hit, shelter, country, feature)
      return Result.new(lat, lng, "nominatim", hit_precision(hit, precision))
    end
    nil
  end

  # Up to `limit` places for "Find on map" in the facility form: the matches of the most precise
  # query that finds any (the full address, else the city, else the state or country), as
  # [hit, precision] pairs. The hit has Nominatim's address details for the formatted address.
  def nominatim_candidates(shelter, limit: 3)
    country = country_code(shelter)
    nominatim_queries(shelter, country).each do |query, precision, feature|
      hits = nominatim_hits(query, country, feature, limit).select do |hit|
        MapRegions.plausible?(shelter, hit["lat"].to_f, hit["lon"].to_f) && in_state?(hit, shelter, country, feature)
      end
      return hits.map { |hit| [ hit, hit_precision(hit, precision) ] } if hits.any?
    end
    []
  end

  CENSUS_ADDRESS_URL = "https://geocoding.geo.census.gov/geocoder/locations/address".freeze

  # The Census matches for one US street address, as [matched address, lat, lng] (at most `limit`).
  def census_candidates(shelter, limit: 3)
    return [] unless (street = us_street(shelter))
    params = { street:, city: town(shelter), state: state_code(shelter), zip: zip(shelter), benchmark: "Public_AR_Current", format: "json" }.compact
    uri = URI("#{CENSUS_ADDRESS_URL}?#{params.to_query}")
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) { |http| http.get(uri.request_uri) }
    raise "Census geocoder HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body).dig("result", "addressMatches").to_a.first(limit).filter_map do |match|
      lng, lat = match.dig("coordinates", "x").to_f, match.dig("coordinates", "y").to_f
      [ match["matchedAddress"].to_s, lat, lng ] if MapRegions.plausible?(shelter, lat, lng)
    end
  rescue StandardError => e
    @logger.warn("Census lookup failed: #{e.message}")
    []
  end

  # One request a second to Nominatim across all of the site's processes (its usage policy),
  # taking turns through the shared cache; gives up waiting after about five seconds.
  def self.nominatim_turn
    20.times do
      return if Rails.cache.write("nominatim/turn", true, unless_exist: true, expires_in: 1.1.seconds)
      sleep 0.25
    end
  end

  private

  def nominatim_queries(shelter, country)
    region = state_name(shelter, country)
    queries = []
    # No real city ("Statewide", "Various", blank): the street or county alone matches a random town.
    if (city = town(shelter))
      parish = self.class.real_town(shelter.parish)
      place = [ city, parish, region ].compact
      street = address_lines(shelter).first
      queries << [ [ street, *place ].join(", "), "address" ] if street.present?
      queries << [ place.join(", "), "town" ]
      # A wrong or misspelled county ("New Iberia, Lafayette") hides the city; try without it.
      queries << [ [ city, region ].compact.join(", "), "town" ] if parish
    end
    # Last resort: the state, else the country itself. These ask for the state or country
    # as such ("Washington" the state, not Washington, DC).
    if country
      queries << [ [ region, Country.name_for(country.upcase) ].join(", "), "region", "state" ] if region
      queries << [ Country.name_for(country.upcase), "region", "country" ]
      # OpenStreetMap maps some countries as disputed areas, not countries: Palestine (bug bash 261020-007).
      queries << [ Country.name_for(country.upcase), "region" ]
    end
    queries
  end

  def hit_precision(hit, precision)
    return "region" if precision == "region"
    precision == "town" || TOWN_TYPES.include?(hit["addresstype"]) || hit["category"] == "boundary" ? "town" : "address"
  end

  # A US match must be in the facility's own state ("Columbus, MS" is not Columbus, Ohio); a match
  # without a state is not trusted, except the United States itself.
  def in_state?(hit, shelter, country, feature = nil)
    return true if country != "us" || feature == "country" || !US_STATES.include?(state_code(shelter))
    hit.dig("address", "ISO3166-2-lvl4").to_s == "US-#{state_code(shelter)}"
  end

  # The state spelled out: a bare code is read as a city ("LA" is Los Angeles, "WA" Washington, DC).
  # The state field holds two letters, so other countries' states are never asked for.
  def state_name(shelter, country)
    Country::US_STATE_NAMES[state_code(shelter)] if country == "us"
  end

  def town(shelter) = self.class.real_town(shelter.town)

  def nominatim_search(query, country, feature = nil) = nominatim_hits(query, country, feature, 1).first

  def nominatim_hits(query, country, feature, limit)
    key = [ query.downcase.squish, country, feature, limit ]
    @lookup_failed = true if failed_queries.include?(key)
    return @nominatim_cache[key] if @nominatim_cache.key?(key)
    if @last_nominatim_at && (wait = @nominatim_interval - (Process.clock_gettime(Process::CLOCK_MONOTONIC) - @last_nominatim_at)).positive?
      sleep(wait)
    end
    self.class.nominatim_turn
    # Names in the page's language ("Haiti", not "Ayiti") for the addresses offered in the form.
    params = { q: query, format: "jsonv2", limit:, addressdetails: 1, "accept-language": I18n.locale }
    params[:countrycodes] = country if country
    params[:featureType] = feature if feature
    uri = URI("#{NOMINATIM_URL}?#{params.to_query}")
    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = "ReliefDB facility geocoder (#{ENV.fetch('PUBLIC_SITE_URL', 'https://reliefdb.org')})"
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 30) { |http| http.request(request) }
    @last_nominatim_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    raise "Nominatim HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    @nominatim_cache[key] = JSON.parse(response.body).to_a
  rescue StandardError => e
    @logger.warn("Nominatim lookup failed for #{query.inspect}: #{e.message}")
    @lookup_failed = true
    failed_queries << key
    @nominatim_cache[key] = []
  end

  def failed_queries = (@failed_queries ||= Set.new)

  def save(shelter, result, stats)
    unless MapRegions.plausible?(shelter, result.latitude, result.longitude)
      @logger.warn("Not saving #{result.latitude},#{result.longitude} for facility #{shelter.id}: outside its state or country")
      shelter.update_columns(geocode_status: "not_found")
      return stats[:rejected] += 1
    end
    shelter.update_columns(latitude: result.latitude, longitude: result.longitude, geocoded_at: Time.current,
                           geocode_source: result.source, geocode_precision: result.precision, geocode_status: nil)
    stats[result.source] += 1
  end

  def address_lines(shelter)
    shelter.address.to_s.split(/[\r\n]+/).map { |line| line.gsub(COORDINATES, "").squish }
           .reject { |line| line.blank? || line.match?(/\A(scroll|see|nationwide|http)/i) }
  end

  def state_code(shelter)
    shelter.state.to_s.strip.upcase
  end

  def country_code(shelter)
    code = shelter.country.to_s.upcase
    return "us" if code.blank? && US_STATES.include?(state_code(shelter))
    code.downcase if Country::NAMES.key?(code)
  end

  # The 5-digit ZIP for the US Census geocoder.
  def zip(shelter) = shelter.zip.to_s[/\A\d{5}/]
end
