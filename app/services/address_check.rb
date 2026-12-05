# "Find on map" in the facility form: places matching the address as typed, each with a standard
# address and a map position, so the editor can pick one before saving instead of waiting for the
# background geocoder. US street addresses ask the US Census geocoder first; anything else, or an
# address the Census can't match, asks OpenStreetMap Nominatim (one request a second site-wide).
class AddressCheck
  LIMIT = 3
  # Street words kept in capitals when the Census's all-caps address is turned into "1234 Main St NW".
  UPPER_WORDS = /\A(N|S|E|W|NE|NW|SE|SW|PO|US|FM|CR|SR|[A-Z]?\d+[A-Z]*)\z/

  Candidate = Struct.new(:label, :latitude, :longitude, :source, :precision, :fields, keyword_init: true)

  def initialize(attributes, geocoder: FacilityGeocoder.new)
    @shelter = Shelter.new(attributes.to_h.slice(*Shelter::ADDRESS_FIELDS))
    @geocoder = geocoder
  end

  def candidates
    if (typed = @geocoder.embedded(@shelter))
      return [ Candidate.new(label: format("%.5f, %.5f", typed.latitude, typed.longitude), latitude: typed.latitude,
                             longitude: typed.longitude, source: typed.source, precision: typed.precision, fields: {}) ]
    end
    found = census.presence || nominatim
    found.uniq { |candidate| [ candidate.latitude.round(4), candidate.longitude.round(4) ] }.first(LIMIT)
  end

  private

  def census
    @geocoder.census_candidates(@shelter, limit: LIMIT).map do |matched, lat, lng|
      street, city, state, zip = matched.split(",").map(&:strip)
      Candidate.new(label: [ words(street), words(city), state, zip ].compact_blank.join(", "), latitude: lat, longitude: lng,
                    source: "census", precision: "address",
                    fields: { address: words(street), town: words(city), state:, zip:, country: "US" }.compact_blank)
    end
  end

  def nominatim
    @geocoder.nominatim_candidates(@shelter, limit: LIMIT).map do |hit, precision|
      Candidate.new(label: hit["display_name"].to_s, latitude: hit["lat"].to_f, longitude: hit["lon"].to_f,
                    source: "nominatim", precision:, fields: fields(hit["address"].to_h, precision))
    end
  end

  # The form's fields from Nominatim's address details; only what the match is precise enough for.
  def fields(address, precision)
    country = address["country_code"].to_s.upcase.presence
    us = country == "US"
    fields = { country: (country if Country::NAMES.key?(country)) }
    fields[:state] = address["ISO3166-2-lvl4"].to_s.delete_prefix("US-") if us && address["ISO3166-2-lvl4"].to_s.start_with?("US-")
    return fields.compact if precision == "region"
    fields[:town] = address.values_at("city", "town", "village", "hamlet", "municipality").compact.first
    fields[:parish] = address["county"].to_s.sub(/\s+(County|Parish|Borough)\z/i, "").presence
    if precision == "address"
      fields[:address] = [ address["house_number"], address["road"] ].compact.join(" ").presence
      postcode = address["postcode"].to_s.squish.upcase
      fields[:zip] = us ? postcode[/\A\d{5}/] : postcode[Shelter::POSTAL_CODE]
    end
    fields.compact
  end

  def words(text)
    text.to_s.split.map { |word| word.match?(UPPER_WORDS) ? word : word.capitalize }.join(" ").presence
  end
end
