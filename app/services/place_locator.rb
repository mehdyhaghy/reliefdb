require "net/http"

# Resolves a typed place (town and state, ZIP, address) to coordinates: facilities' own
# towns first, then OpenStreetMap Nominatim (cached).
module PlaceLocator
  module_function

  # country: optional ISO code to search within (for example "VE" for a town in Venezuela).
  def locate(query, country: nil)
    query = query.to_s.squish.first(120)
    return if query.blank?
    country = country.to_s.upcase.presence
    country = nil unless Country::NAMES.key?(country)
    (local(query) if country.in?([ nil, "US" ])) ||
      Rails.cache.fetch([ "map-locate/v2", query.downcase, country ], expires_in: 30.days, skip_nil: true) { nominatim(query, country) }
  end

  def local(query)
    with_coords = Shelter.where.not(latitude: nil).where.not(longitude: nil)
    rows = if query.match?(/\A\d{5}\z/)
      with_coords.where(country: "US", zip: query)
    elsif (town, state = query.split(",", 2).map(&:strip)) && state&.match?(/\A[A-Za-z]{2}\z/)
      with_coords.where("LOWER(TRIM(shelters.town)) = ? AND UPPER(TRIM(shelters.state)) = ?", town.downcase, state.upcase)
    end
    return unless rows
    lat, lng, count = rows.pick(Arel.sql("AVG(latitude)"), Arel.sql("AVG(longitude)"), Arel.sql("COUNT(*)"))
    { lat: lat.to_f.round(5), lng: lng.to_f.round(5), label: query, zoom: 12 } if count.to_i.positive?
  end

  def nominatim(query, country = nil)
    params = { q: query, format: "jsonv2", limit: 1 }
    params[:countrycodes] = country.downcase if country
    uri = URI("#{FacilityGeocoder::NOMINATIM_URL}?#{params.to_query}")
    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = "ReliefDB map search (#{ENV.fetch('PUBLIC_SITE_URL', 'https://reliefdb.org')})"
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 8) { |http| http.request(request) }
    hit = JSON.parse(response.body).first if response.is_a?(Net::HTTPSuccess)
    return unless hit
    south, north, west, east = Array(hit["boundingbox"]).map(&:to_f)
    { lat: hit["lat"].to_f.round(5), lng: hit["lon"].to_f.round(5), label: hit["display_name"].to_s.first(120), zoom: 12,
      bounds: ([ [ south, west ], [ north, east ] ] if hit["boundingbox"].to_a.size == 4) }.compact
  rescue StandardError => e
    Rails.logger.warn("Place lookup failed: #{e.message}")
    nil
  end

  REVERSE_URL = "https://nominatim.openstreetmap.org/reverse".freeze

  # City and country for coordinates, e.g. { city: "Chicago", state: "IL", country: "US",
  # label: "Chicago, IL" }. Rounded to about 1 km before leaving the server (and for caching).
  def reverse(lat, lng)
    lat, lng = Float(lat, exception: false), Float(lng, exception: false)
    return unless lat&.between?(-90, 90) && lng&.between?(-180, 180)
    lat, lng = lat.round(2), lng.round(2)
    Rails.cache.fetch([ "map-reverse/v1", lat, lng ], expires_in: 30.days, skip_nil: true) { nominatim_reverse(lat, lng) }
  end

  def nominatim_reverse(lat, lng)
    uri = URI("#{REVERSE_URL}?#{{ lat:, lon: lng, format: 'jsonv2', zoom: 10, addressdetails: 1 }.to_query}")
    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = "ReliefDB map search (#{ENV.fetch('PUBLIC_SITE_URL', 'https://reliefdb.org')})"
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 8) { |http| http.request(request) }
    address = JSON.parse(response.body)["address"] if response.is_a?(Net::HTTPSuccess)
    return unless address.is_a?(Hash)
    country = address["country_code"].to_s.upcase.presence
    city = address.values_at("city", "town", "village", "hamlet", "municipality", "county").compact.first
    state = address["ISO3166-2-lvl4"].to_s.split("-", 2).last if country == "US"
    label = country == "US" ? [ city, state ].compact.join(", ") : city
    { city:, state:, country:, label: label.presence }.compact
  rescue StandardError => e
    Rails.logger.warn("Reverse place lookup failed: #{e.message}")
    nil
  end
end
