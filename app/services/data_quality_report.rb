# Read-only checks that surface records likely to need cleanup by an admin.
class DataQualityReport
  LIMIT = 50
  PER_PAGE = 50
  # Facility types with no public street address (phone lines, regions, donors,
  # private households, internal records).
  NON_PHYSICAL_TYPES = [ 4, 5, 6, 13, 15 ].freeze
  STALE_AFTER = 3.years

  blank = ->(column) { "TRIM(COALESCE(shelters.#{column}::text, '')) = ''" }
  physical = "COALESCE(shelters.facility_type, 0) NOT IN (#{NON_PHYSICAL_TYPES.join(', ')})"
  us_state = "UPPER(TRIM(COALESCE(shelters.state, ''))) IN (#{FacilityGeocoder::US_STATES.map { |s| "'#{s}'" }.join(', ')})"
  junk_phone = "TRIM(COALESCE(shelters.main_phone, '')) <> '' AND " \
               "(LENGTH(REGEXP_REPLACE(shelters.main_phone, '[^0-9]', '', 'g')) < 7 OR shelters.main_phone ~* '(https?://|www\\.|@)')"
  no_phone = "(#{blank.call('main_phone')} OR (#{junk_phone}))"

  # key => [title, description, SQL condition, field label for the "missing" column]
  # The English text here is the default; the interface shows data_quality_report.checks.<key>.*
  FACILITY_CHECKS = {
    missing_address: [ "Missing street address", "A place people can visit has no street address, so it cannot be found or mapped precisely.",
                       "#{physical} AND #{blank.call('address')}", "street address" ],
    missing_town_or_state: [ "Missing city, state or country",
                             "City or country is blank, or a US place people can visit has no state, so the facility does not show up in location searches.",
                             "#{blank.call('town')} OR #{blank.call('country')} OR (#{physical} AND shelters.country = 'US' AND #{blank.call('state')})",
                             "city, state or country" ],
    missing_zip: [ "Missing ZIP code", "A US facility people can visit has no ZIP code.",
                   "#{physical} AND #{us_state} AND #{blank.call('zip')}", "ZIP code" ],
    bad_us_zip: [ "US ZIP code not 5 digits", "A US facility's ZIP code isn't 5 digits or ZIP+4 (12345-6789), so it may be mistyped.",
                  "shelters.country = 'US' AND NOT #{blank.call('zip')} AND shelters.zip !~ '^[0-9]{5}(-[0-9]{4})?$'", "ZIP code" ],
    no_contact: [ "No way to contact", "No usable phone number, email, website or client contact.",
                  "#{no_phone} AND #{blank.call('email')} AND #{blank.call('website')} AND #{blank.call('client_contact_phone')} AND #{blank.call('client_contact_email')}",
                  "contact details" ],
    junk_phone: [ "Phone field without a usable number",
                  "Main phone is filled in but has fewer than 7 digits or contains a link or email address (for example \"SCROLL DOWN\" or a website).",
                  junk_phone, "usable phone" ],
    unknown_type: [ "Facility type unknown", "The type is \"Unknown\", so the facility cannot be filtered by type.",
                    "COALESCE(shelters.facility_type, 0) = 0", "facility type" ],
    unknown_status: [ "Status unknown", "The status is \"Unknown\", so visitors cannot tell whether it is open.",
                      "COALESCE(shelters.status, 0) = 0", "status" ],
    no_coordinates: [ "No map location", "No coordinates; the facility does not appear on the map.",
                      "shelters.latitude IS NULL OR shelters.longitude IS NULL", "map location" ],
    odd_name: [ "Names starting with punctuation or \"00\"", "Often notes or placeholders written as facility names to sort them to the top.",
                "shelters.name ~ '^[^[:alnum:]]' OR shelters.name ~ '^00' OR TRIM(COALESCE(shelters.name, '')) = ''", nil ],
    stale: [ "Not updated in 3 years", "Records untouched for years may describe closed or changed services.",
             "shelters.updated_at IS NULL OR shelters.updated_at < (CURRENT_DATE - INTERVAL '3 years')", nil ]
  }.freeze

  # Critical gaps counted for the "needs attention" score.
  SCORED = %i[missing_address missing_town_or_state missing_zip no_contact unknown_type unknown_status no_coordinates].freeze
  SCORE_SQL = SCORED.map { |key| "(CASE WHEN #{FACILITY_CHECKS[key][2]} THEN 1 ELSE 0 END)" }.join(" + ").freeze
  ATTENTION_THRESHOLD = 3

  CATEGORY_CHECKS = {
    odd_category: [
      "Category names starting with a digit, \"*\" or \"Z -\"",
      "Prefixes used to force sort order; consider clearer names.",
      "categories.name ~ '^[0-9*]' OR categories.name LIKE 'Z -%'"
    ]
  }.freeze

  Check = Struct.new(:key, :title, :description, :kind, :scope) do
    def count = @count ||= scope.unscope(:select, :order).count(:all)
    def records = @records ||= scope.limit(LIMIT).to_a
  end

  # Filters: state, county, status ("open", "closed" or blank for all).
  def initialize(filters = {})
    @filters = filters.to_h.symbolize_keys.slice(:state, :county, :status)
  end

  attr_reader :filters

  def facility_scope
    scope = Shelter.all
    scope = scope.where("UPPER(TRIM(shelters.state)) = ?", @filters[:state].to_s.strip.upcase) if @filters[:state].present?
    scope = scope.where("LOWER(TRIM(shelters.parish)) = ?", @filters[:county].to_s.strip.downcase) if @filters[:county].present?
    scope = scope.where.not(status: 3) if @filters[:status] == "open"
    scope = scope.where(status: 3) if @filters[:status] == "closed"
    scope
  end

  def checks
    @checks ||= [ attention_check ] +
                FACILITY_CHECKS.map { |key, (title, description, sql)| Check.new(key, *self.class.text(key, title, description), :facility, facility_scope.where(sql).order(:name, :id)) } +
                CATEGORY_CHECKS.map { |key, (title, description, sql)| Check.new(key, *self.class.text(key, title, description), :category, Category.where(sql).order(:name).preload(:items)) }
  end

  def check(key)
    checks.find { |check| check.key.to_s == key.to_s }
  end

  def attention_check
    Check.new(:needs_attention, *self.class.text(:needs_attention, "Needs attention", "Facilities missing %{threshold} or more critical details, worst first."), :facility,
              facility_scope.where(Arel.sql("(#{SCORE_SQL}) >= #{ATTENTION_THRESHOLD.to_i}"))
                            .select("shelters.*", "(#{SCORE_SQL}) AS attention_score")
                            .order(Arel.sql("attention_score DESC, shelters.name")))
  end

  # Labels of the critical details a facility is missing.
  def self.missing_for(shelter)
    @missing_sql ||= SCORED.map { |key| "(CASE WHEN #{FACILITY_CHECKS[key][2]} THEN 1 ELSE 0 END) AS #{key}" }.join(", ")
    row = Shelter.where(id: shelter.id).select(Arel.sql(@missing_sql)).take
    return [] unless row
    SCORED.select { |key| row[key].to_i == 1 }.map { |key| missing_label(key) }
  end

  def self.missing_by_id(ids)
    return {} if ids.empty?
    columns = SCORED.map { |key| "(CASE WHEN #{FACILITY_CHECKS[key][2]} THEN 1 ELSE 0 END) AS #{key}" }.join(", ")
    Shelter.where(id: ids).select("shelters.id", Arel.sql(columns)).to_h do |row|
      [ row.id, SCORED.select { |key| row[key].to_i == 1 }.map { |key| missing_label(key) } ]
    end
  end

  # [title, description] for a check in the current interface language.
  def self.text(key, title, description)
    scope = "data_quality_report.checks.#{key}"
    [ I18n.t("title", scope: scope, default: title),
      I18n.t("description", scope: scope, default: description, threshold: ATTENTION_THRESHOLD) ]
  end

  # The "missing" label for a scored check, e.g. "street address".
  def self.missing_label(key)
    I18n.t("missing", scope: "data_quality_report.checks.#{key}", default: FACILITY_CHECKS[key][3] || FACILITY_CHECKS[key][0].downcase)
  end
end
