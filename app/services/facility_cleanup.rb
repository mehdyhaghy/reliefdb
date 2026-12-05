# One-off data cleanup for facilities imported from the legacy database:
#   * archives junk records ("DELETE", "duplicate", "BLANK", empty names, throwaway tests);
#   * fills a missing US state from the ZIP code or a "Town, ST 12345" line in the address;
#   * fills a missing country from the region ("Nationwide" => US, "Worldwide" => ALL).
# Runs as a dry run unless apply: true.
class FacilityCleanup
  JUNK_NAME = /\A[\W_]*(delete|deleted|dupe?|duplicate|blank)(\d|[\W_]|\z)/i
  # Throwaway test entries and records marked as duplicates; real records that merely
  # mention testing ("COVID-19 Test Site Finder") are left alone.
  TEST_NAME = /\A\s*(test(ing)?|terra\s*test|dfsfstest facility)\s*\z|please ignore|\A\S+.*['’]s test site\z|duplicate record/i
  # Names that only flag a record for review; reported, never archived automatically.
  REVIEW_NAME = /\b(delete|deleted|duplicate|dupe)\b|\A\s*test\s*\z/i
  ADDRESS_STATE = /,?\s*\b([A-Z]{2})\.?\s+(\d{5})(?:-\d{4})?\b/
  TOWN_STATE = /,\s*([A-Za-z]{2})\s*\z/
  NATIONWIDE = /\A\s*(nation\s*wide|national)\s*\z/i
  WORLDWIDE = /\A\s*(world\s*wide|international|worldwide\s*\/\s*online)\s*\z/i

  # First three ZIP digits => state (USPS ranges).
  ZIP3_RANGES = {
    "MA" => [ 10..27, 55..55 ], "RI" => [ 28..29 ], "NH" => [ 30..38 ], "ME" => [ 39..49 ], "VT" => [ 50..54, 56..59 ],
    "CT" => [ 60..69 ], "NJ" => [ 70..89 ], "NY" => [ 5..5, 100..149 ], "PR" => [ 6..7, 9..9 ], "VI" => [ 8..8 ],
    "PA" => [ 150..196 ], "DE" => [ 197..199 ], "DC" => [ 200..200, 202..205, 569..569 ], "VA" => [ 201..201, 220..246 ],
    "MD" => [ 206..219 ], "WV" => [ 247..268 ], "NC" => [ 270..289 ], "SC" => [ 290..299 ], "GA" => [ 300..319, 398..399 ],
    "FL" => [ 320..339, 341..349 ], "AL" => [ 350..369 ], "TN" => [ 370..385 ], "MS" => [ 386..397 ], "KY" => [ 400..427 ],
    "OH" => [ 430..459 ], "IN" => [ 460..479 ], "MI" => [ 480..499 ], "IA" => [ 500..528 ], "WI" => [ 530..549 ],
    "MN" => [ 550..567 ], "SD" => [ 570..577 ], "ND" => [ 580..588 ], "MT" => [ 590..599 ], "IL" => [ 600..629 ],
    "MO" => [ 630..658 ], "KS" => [ 660..679 ], "NE" => [ 680..693 ], "LA" => [ 700..714 ], "AR" => [ 716..729 ],
    "OK" => [ 730..732, 734..749 ], "TX" => [ 733..733, 750..799, 885..885 ], "CO" => [ 800..816 ], "WY" => [ 820..831 ],
    "ID" => [ 832..838 ], "UT" => [ 840..847 ], "AZ" => [ 850..865 ], "NM" => [ 870..884 ], "NV" => [ 889..898 ],
    "CA" => [ 900..961 ], "HI" => [ 967..968 ], "GU" => [ 969..969 ], "OR" => [ 970..979 ], "WA" => [ 980..994 ],
    "AK" => [ 995..999 ]
  }.freeze

  Result = Struct.new(:archived, :states, :countries, :review, :unresolved, keyword_init: true)

  # The state a US ZIP ("02134", "02134-1234") belongs to; legacy numbers may have lost their leading zeros.
  def self.state_for_zip(zip)
    digits = zip.to_s.strip[/\A(\d{1,5})(?:-\d{4})?\z/, 1]
    return if digits.nil? || digits.to_i.zero?
    prefix = digits.to_i / 100
    ZIP3_RANGES.find { |_, ranges| ranges.any? { |range| range.cover?(prefix) } }&.first
  end

  def initialize(apply: false, user: nil)
    @apply = apply
    @user = user
  end

  def run
    result = Result.new(archived: [], states: [], countries: [], review: [], unresolved: [])
    Shelter.find_each do |shelter|
      if junk?(shelter)
        result.archived << shelter
        shelter.archive!(@user) if @apply
        next
      end
      result.review << shelter if shelter.name.to_s.match?(REVIEW_NAME)
      fill_country(shelter, result)
      fill_state(shelter, result)
    end
    result
  end

  def junk?(shelter)
    name = shelter.name.to_s
    name.match?(JUNK_NAME) || name.match?(TEST_NAME) || !name.match?(/[[:alnum:]]/)
  end

  private

  # Fills a missing state from the facility's own address, town ("Carlisle, MA") or ZIP code;
  # map coordinates are not trusted (many legacy ones were geocoded to the wrong place).
  # Nationwide US records with a head-office address get that office's state.
  def fill_state(shelter, result)
    return if shelter.state.present? || !shelter.country.in?([ nil, "US" ])
    state, source = state_from_address(shelter) || state_from_town(shelter) || state_from_zip(shelter)
    unless state
      result.unresolved << shelter if shelter.country.nil?
      return
    end
    result.states << [ shelter, state, source ]
    shelter.update_columns(state: state, country: "US") if @apply
    shelter.country = "US"
  end

  def state_from_address(shelter)
    shelter.address.to_s.scan(ADDRESS_STATE).each do |state, zip|
      return [ state, "address" ] if Country::US_STATES.include?(state) && self.class.state_for_zip(zip) == state
    end
    nil
  end

  def state_from_town(shelter)
    state = shelter.town.to_s[TOWN_STATE, 1]&.upcase
    [ state, "town" ] if Country::US_STATES.include?(state)
  end

  # A bare number is only trusted as a US ZIP for US records, or when nothing points abroad
  # (foreign postcodes such as Melbourne's 3004 look the same).
  def state_from_zip(shelter)
    return unless shelter.country == "US" || us_coordinates?(shelter)
    state = self.class.state_for_zip(shelter.zip)
    [ state, "zip" ] if state
  end

  def us_coordinates?(shelter)
    return false if shelter.latitude.blank? || shelter.longitude.blank?
    shelter.latitude.between?(17, 72) && shelter.longitude.between?(-180, -64)
  end

  def fill_country(shelter, result)
    return if shelter.country.present?
    country = Country::WORLDWIDE if shelter.region.to_s.match?(WORLDWIDE)
    country = "US" if shelter.region.to_s.match?(NATIONWIDE)
    return unless country
    result.countries << [ shelter, country ]
    shelter.update_columns(country: country) if @apply
    shelter.country = country
  end
end
