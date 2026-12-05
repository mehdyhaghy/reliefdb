require "model_extensions"
require "uri"

class Shelter < ApplicationRecord
  include Auditable
  # Store real UTF-8 characters: decode HTML character codes and repair legacy encoding damage.
  normalizes(*TextEncodingRepair.columns_for("Shelter"), with: ->(value) { TextEncodingRepair.repair(value) })
  has_many :conditions
  has_many :needs, -> { order("urgency") }
  has_many :surpluses, class_name: "Surplus"
  alias surplus surpluses
  has_and_belongs_to_many :resources, -> { order("kind, name") }
  has_and_belongs_to_many :users
  has_many :campaign_memberships, dependent: :destroy
  has_many :favorites, as: :favoritable, dependent: :delete_all
  has_many :campaigns, through: :campaign_memberships

  include Archivable

  validates_presence_of :name
  # New facilities need a place; legacy records with gaps can still be edited.
  # City is optional: statewide, countrywide and moving operations have none.
  validates_presence_of :country, on: :create
  validates_presence_of :state, on: :create, if: -> { country == "US" }
  # A US state must be a real one, or "US" for Nationwide: no one state, and no pin (bug bash 261018-011).
  validates :state, inclusion: { in: ->(_) { Country::US_STATES + Country::US_TERRITORIES + [ NATIONWIDE ] } },
                    if: -> { country == "US" && state.present? && will_save_change_to_state? }
  before_validation { self.state = state.strip.upcase if country == "US" && state.present? }
  # Postal codes as written locally: "02134", "SW1A 1AA", "01310-100". A US ZIP must be 5 digits or
  # ZIP+4 ("123456789" is written 12345-6789); elsewhere letters, digits, spaces and dashes.
  US_ZIP = /\A\d{5}(-\d{4})?\z/
  POSTAL_CODE = /\A[A-Z0-9](?:[A-Z0-9 -]{0,10}[A-Z0-9])?\z/
  before_validation do
    self.zip = zip.to_s.squish.upcase.presence
    self.zip = "#{zip[0, 5]}-#{zip[5, 4]}" if country == "US" && zip&.match?(/\A\d{9}\z/)
  end
  validates :zip, format: { with: US_ZIP, message: :us_zip }, if: -> { country == "US" && zip.present? && will_save_change_to_zip? }
  validates :zip, format: { with: POSTAL_CODE, message: :postal_code }, length: { maximum: 12 },
                  if: -> { country != "US" && zip.present? && will_save_change_to_zip? }
  # The form's "Nationwide" box: ticked sets the state; unticked on a nationwide record clears it.
  before_validation do
    if nationwide_choice == "1" && country == "US" then self.state = NATIONWIDE
    elsif nationwide_choice == "0" && state == NATIONWIDE && state_in_database == NATIONWIDE then self.state = nil
    end
  end
  before_save :clear_position, if: :nationwide?
  validates :country, inclusion: { in: ->(_) { [ Country::WORLDWIDE, *Country::NAMES.keys ] } }, allow_blank: true

  belongs_to :cond_updated_by, class_name: "User", foreign_key: "cond_updated_by_id", optional: true
  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  before_create :set_def_cupd
  after_commit :regeocode, on: [ :create, :update ], if: :location_changed?
  before_save :mark_position, if: -> { (will_save_change_to_latitude? || will_save_change_to_longitude?) && latitude.present? && longitude.present? }

  # Where a position picked with "Find on map" in the form came from; blank when typed or dragged.
  attr_accessor :position_source, :position_precision
  # Unknown is blank, not an empty string (bug bash 261020-003).
  before_validation { self.temp_perm = temp_perm.presence }

  # The form's "Nationwide" box: "1" or "0".
  attr_accessor :nationwide_choice
  PICKED_SOURCES = %w[census nominatim address_text].freeze
  PICKED_PRECISIONS = %w[address address_approx town region exact].freeze

  ADDRESS_FIELDS = %w[address town parish state country zip].freeze

  def country_name = Country.name_for(country)

  # Compatibility method for legacy code that expects updated_by
  def updated_by
    updated_by_user
  end

  validates_presence_of :client_contact_name,
                        if: :has_client_contact_info?,
                        message: :client_contact_required
  validates :public_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true, length: { maximum: 255 }
  validates_numericality_of :waiting_list, allow_nil: true
  validates_inclusion_of :waiting_list, in: 0..104, allow_nil: true
  validates_presence_of :fee_amount,
                        if: :fee_is_required?,
                        message: :fee_required

  @@SORTS = {
             "Region" => blank_last_sort("shelters.region"),
             "Town" => blank_last_sort("shelters.town"),
             "County" => blank_last_sort("shelters.parish"),
             "Org" => blank_last_sort("shelters.organization"),
             "State" => blank_last_sort("shelters.state"),
             "Type" => blank_last_sort("shelters.facility_type"),
             "Name" => blank_last_sort("shelters.name"),
             "Address" => blank_last_sort("shelters.address"),
             "Hours" => blank_last_sort("shelters.hours"),
             "DC?" => "shelters.dc DESC",
             "Main Phone" => blank_last_sort("shelters.main_phone"),
             "Status" => "shelters.status",
             "Cond Upd" => "shelters.cond_updated_at DESC",
             "Update" => "shelters.updated_at DESC"
            }
  #-----new code below this line---------------------------------
  def user_can_update(user)
    if user
      if user.priv_write or self.users.collect { |usr| usr.id }.include?(user.id)
        true
      else
        false
      end
    else
      false
    end
  end

  # Yes / No / Unknown shown in the visitor's language.
  class YesNo < YesNoUnknown
    include TranslatedLevels
    @levels = YesNoUnknown.levels

    def self.i18n_key = "yes_no_unknown"
  end

  def pallet_jack
    YesNo.new(read_attribute("pallet_jack"))
  end

  def fee_is_required?
    is_fee_required == "Yes"
  end

  def temporary_service?
    temp_perm == "Temporary"
  end

  def service_temp_perm
    return "" if temp_perm.nil?
    out = temp_perm
    if temp_perm == "Temporary" and not planned_enddate.blank?
      out << " - Ending " + planned_enddate.to_s
    end
    out
  end

  def has_client_contact_info?
    (not client_contact_address.blank?) || (not client_contact_phone.blank?) || (not client_contact_email.blank?) ||false
  end

  def waiting_list_text
    if waiting_list.blank? || waiting_list == 0
      "No"
    else
      out = "#{waiting_list} Weeks"
      out <<  ("..." + waiting_list_explanation) if not waiting_list_explanation.blank?
      out
    end
  end

  #-----new code above this line---------------------------------
  def self.sorts
    @@SORTS
  end

  def self.default_sort_name
    "Name"
  end

  def self.last_sort
    "Name"
  end

  def condition_items(cls = Condition)
    @condition_items ||= {}
    @condition_items[cls] ||= self.send(cls.to_s.pluralize.downcase).map { |c| c.item_id }
  end

  def surplus_items
    @surplus_items ||= surpluses.map { |c| c.item_id }
  end

  def self.shelter_ids_for(conditions = nil, order = nil)
    conditions = "WHERE " + sanitize_sql(conditions) if conditions
    order = "ORDER BY " + sanitize_sql(order) if order
    if conditions and conditions.index("shelters_users")
      tables = "shelters, shelters_users"
    else
      tables = "shelters"
    end
    ActiveRecord::Base.connection.select_all("SELECT shelters.id FROM #{tables} #{conditions} #{order};").map { |r| r["id"].to_i }
  end

  def self.find_with_upd_names(id)
    find_all_with_upd_names([ "shelters.id = ?", id ], nil, 1, nil)[0]
  end
  def self.find_all_with_upd_names(conditions = nil, order = nil, limit = nil, offset = nil)
    conditions = "WHERE " + sanitize_sql(conditions) if conditions
    order = "ORDER BY " + sanitize_sql(order) if order
    limit = "LIMIT #{sanitize_sql(limit)}" if limit
    offset = "OFFSET #{sanitize_sql(offset)}" if offset
    find_by_sql("SELECT shelters.*, u1.firstname AS updfn, u1.lastname AS updln, u2.firstname AS cupdfn, u2.lastname AS cupdln FROM shelters LEFT OUTER JOIN users u1 ON u1.id = shelters.updated_by_id LEFT OUTER JOIN users u2 ON u2.id = shelters.cond_updated_by_id #{conditions} #{order} #{limit} #{offset};")
  end

  MATCH_LIMIT = 500

  # Conditions at other facilities that match this facility's own conditions:
  # availability matches are needs elsewhere for items this facility has available;
  # need matches are availability elsewhere for items this facility needs.
  # Includes the distance in meters when both facilities have coordinates.
  # Match radius choices in miles (nil: any distance); most work is local, so 50 is the start.
  MATCH_RADII = [ 10, 50, 250, nil ].freeze
  DEFAULT_MATCH_RADIUS = 50

  CLOSED = 3
  # The state of a US facility working nationwide, with no one state (bug bash 261018-011).
  NATIONWIDE = "US"
  # Closed facilities are hidden from visitors and basic users; admins can ask for them.
  scope :not_closed, -> { where("COALESCE(shelters.status, 0) != ?", CLOSED) }

  def closed? = read_attribute(:status).to_i == CLOSED

  # "Ayer, MA" in a search box: the city in that US state (bug bash: many towns share a name).
  def self.town_and_state(term)
    town, state = term.to_s.delete("?").split(",", 2).map(&:strip)
    [ town, state.upcase ] if town.present? && state.to_s.match?(/\A[A-Za-z]{2}\z/) && (Country::US_STATES + Country::US_TERRITORIES).include?(state.upcase)
  end

  def self.town_and_state_sql(term)
    town, state = town_and_state(term)
    sanitize_sql_array([ "(LOWER(TRIM(shelters.town)) LIKE LOWER(?) AND UPPER(TRIM(shelters.state)) = ?)", "%#{sanitize_sql_like(town)}%", state ]) if town
  end

  def matches(avail, within_miles: nil, include_closed: false)
    wanted, own = avail ? %w[Need Surplus] : %w[Surplus Need]
    scope = Condition.joins(:shelter, :item).preload(:shelter, :item)
                     .where(type: wanted, item_id: conditions.where(type: own).select(:item_id))
                     .where.not(shelter_id: id)
    scope = scope.merge(Shelter.not_closed) unless include_closed
    if latitude.present? && longitude.present?
      scope = scope.where("#{DISTANCE_SQL} <= ?", latitude.to_f, latitude.to_f, longitude.to_f, within_miles * 1609.344) if within_miles
      scope.select("conditions.*", self.class.sanitize_sql_array([ DISTANCE_SELECT, latitude.to_f, latitude.to_f, longitude.to_f ]))
           .order(Arel.sql("distance ASC NULLS LAST"), "items.name").limit(MATCH_LIMIT)
    else
      scope.select("conditions.*", "NULL AS distance").order("items.name", "shelters.name").limit(MATCH_LIMIT)
    end
  end

  # Great-circle distance in meters from a point (lat, lat, lng placeholders) to each
  # facility; NULL when the facility has no coordinates.
  DISTANCE_SQL = <<~SQL.squish.freeze
    CASE WHEN shelters.latitude IS NULL OR shelters.longitude IS NULL THEN NULL ELSE
    12742000 * ASIN(SQRT(POWER(SIN(RADIANS(shelters.latitude - ?) / 2), 2) +
    COS(RADIANS(?)) * COS(RADIANS(shelters.latitude)) * POWER(SIN(RADIANS(shelters.longitude - ?) / 2), 2))) END
  SQL
  DISTANCE_SELECT = "#{DISTANCE_SQL} AS distance".freeze

  def self.distance_sql(lat, lng)
    sanitize_sql_array([ DISTANCE_SQL, lat.to_f, lat.to_f, lng.to_f ])
  end

  def update_cond(user)
    Shelter.where(id: id).update_all(cond_updated_at: Time.current, cond_updated_by_id: user.id)
  end

  def set_def_cupd
    write_attribute("cond_updated_at", Time.current)
  end

  def state=(str)
    write_attribute("state", str.to_s.strip.upcase.presence)
  end

  def country=(str)
    write_attribute("country", str.to_s.strip.upcase.presence)
  end

  def website
    begin
      w = read_attribute("website").to_s.strip
      return nil if w.empty?
      if not w.index("://")
        w = "http://" + w
      end
      uri = URI.parse(w)
      if uri.scheme != "http" and uri.scheme != "https"
  return nil
      end
      return nil if uri.host.to_s.empty?
      uri.select(:scheme)[0] + "://" + uri.select(:host)[0] + uri.request_uri
    rescue
      nil
    end
  end

  def txt_resources
    txt = ""
    for r in resources
      txt << r.kind + ": " + r.name + "\n"
    end
    txt
  end

  def txt_resources=(txt)
    resources = Set.new
    txt.split(/[\r\n]+/).each do |line|
      kind, name = line.split(":").map { |s| s.strip }
      if kind and name and kind.size > 2 and name.size > 2 and not (kind + name).index(":") # Check no extra :s
        if resource = Resource.find_by_kind_and_name(kind, name)
          resources << resource
        else
          resource = Resource.new
          resource.name = name
          resource.kind = kind
          resource.set_updated_by(self.updated_by)
    resource.save
    resources << resource
        end
      end
    end
    self.resources = resources.to_a
  end


  # Coordinates follow the address unless the editor changed them, or picked a place, in the same save.
  def location_changed?
    (saved_changes.keys & ADDRESS_FIELDS).any? && (saved_changes.keys & %w[latitude longitude]).empty? && position_source.blank?
  end

  # Coordinates from the edit form (the geocoder writes with update_columns): a place picked with
  # "Find on map" keeps its source and precision; typed or dragged ones are manual and exact.
  def mark_position
    picked = PICKED_SOURCES.include?(position_source) && PICKED_PRECISIONS.include?(position_precision)
    self.geocode_source = picked ? position_source : "manual"
    self.geocode_precision = picked ? position_precision : "exact"
    self.geocoded_at = Time.current
    self.geocode_status = nil
  end

  # Placed at its city, state or country rather than its address.
  def approximate_location? = %w[town region].include?(geocode_precision)

  # Working across the US with no one state (bug bash 261018-011).
  def nationwide? = country == "US" && state == NATIONWIDE

  # The state for display: "Nationwide" for a nationwide US facility.
  def state_label = nationwide? ? I18n.t("shelters.nationwide") : state

  def regeocode
    # While pending, geocoded_at is when the lookup was asked for.
    update_columns(latitude: nil, longitude: nil, geocoded_at: (Time.current unless nationwide?), geocode_source: nil, geocode_precision: nil,
                   geocode_status: (nationwide? ? nil : "pending"))
    GeocodeFacilityJob.perform_later(id) unless nationwide?
  end

  # A lookup still pending after this long was lost (the server restarted mid-lookup).
  GEOCODE_TIMEOUT = 10.minutes

  # The background map lookup, for the facility page (bug bash 261019-009): "pending", "placed",
  # "failed" (the lookup service did not answer) or "not_found"; nil when there is nothing to show.
  def map_lookup_state
    if country == Country::WORLDWIDE then nil
    elsif geocode_status == "pending"
      geocoded_at.nil? || geocoded_at < GEOCODE_TIMEOUT.ago ? "failed" : "pending"
    elsif geocode_status.present? then geocode_status
    elsif latitude.present? && longitude.present? then "placed"
    end
  end

  # A nationwide facility has no pin.
  def clear_position
    self.latitude = self.longitude = self.geocoded_at = self.geocode_source = self.geocode_precision = self.geocode_status = nil
  end

  def mailing_address
    name + "\n" + mailing_address_without_name
  end

  def mailing_address_without_name
    [ address.presence, [ [ town, state_label ].map { |v| v.to_s.strip }.reject(&:blank?).join(", "), zip.presence ].compact.join(" ").presence,
     (country_name unless country.in?([ nil, "US" ])) ]
      .compact.join("\n")
  end

  def mapping_address
    if address && town && state && address.size > 1
      address.split(/(\r|\n)/)[0].delete("'") + ", " + town + ", " + state
    else
      nil
    end
  end


  class RedCrossStatus < LevelSetting
    include TranslatedLevels
    @levels = { 0 => "Unknown", 1 => "Red Cross Shelter", 2 => "Within 10 Min", 3 => "Have Contacted", 4 => "Have Not Contacted" }
  end

  def red_cross_status
    RedCrossStatus.new(read_attribute("red_cross_status"))
  end

  class Status < ColoredLevelSetting
    include TranslatedLevels
    @levels = { 0 => "Unknown", 1 => "Open", 2 => "Standby", 3=> "Closed" }
    @colors = { 0 => "gray", 1 => "green", 2 => "purple", 3 => "red" }
    # Map pins, in key order; keep in step with STATUS_COLORS in the map scripts.
    PIN_COLORS = { 1 => "#1a7f37", 2 => "#7c3aed", 3 => "#c62828", 0 => "#6b7280" }.freeze
  end

  def status
    Status.new(read_attribute("status"))
  end

  def self.status(status)
    Status.label(status)
  end

  class FacilityType < ColoredLevelSetting
    include TranslatedLevels
    @levels = { 0 => "Unknown", 1 => "Shelter", 2 => "Walk-in Resource", 3 => "Warehouse", 4 => "Donor", 5 => "Unassigned Region/Area", 6 => "Info/Hotline", 7 => "Animal Shelter", 9=> "Supply POD", 10=> "School", 11 => "Open Business*", 12=> "Volunteer Camp", 13 => "Family/Individual", 14=>"Medical Facility", 15=>"Database Training/Admin" }
    @colors = { 0 => "#EEEEEE", 1 => "#FFFFEE", 2 => "#E3FBE9", 3 => "#FFEEFF", 4 => "#EEDDFF", 5 => "#FFEEDD", 6 => "#EEFFFF", 7 => "#FFEEEE", 8 => "#DDEEFF", 9 => "#EEEEFF", 10 => "#FFDDBB", 11 => "#FFAAAA", 12 => "#DDEEFF", 13 => "#CCFFEE", 14=> "#F5EA00", 15=> "#E4D4A1" }

    # Kept so old records still show a name, but not offered for new choices.
    RETIRED = [ 5 ].freeze # "Unassigned Region/Area": regional reach goes in Region / Areas served

    # Types to offer in pickers; a record's own retired type stays selectable.
    def self.selectable(current = nil)
      levels.except(*(RETIRED - [ current.to_i ]))
    end

    def self.default_colors
      @colors
    end

    def self.colors
      default_colors.merge(FacilityTypeColor.overrides)
    end

    # Tabler icons (MIT, app/assets/icons) for each type; admins can pick another from ICON_CHOICES.
    DEFAULT_ICONS = { 0 => "building", 1 => "home-shield", 2 => "door-enter", 3 => "building-warehouse", 4 => "heart-handshake",
                      5 => "map-2", 6 => "phone-call", 7 => "paw", 9 => "package", 10 => "school", 11 => "building-store",
                      12 => "tent", 13 => "users", 14 => "first-aid-kit", 15 => "database" }.freeze
    ICON_CHOICES = %w[baby-carriage bed bolt bottle bowl-spoon building building-church building-community building-hospital
                      building-store building-warehouse bus campfire car database door-enter droplet first-aid-kit flame
                      heart-handshake home home-heart home-shield info-circle lifebuoy map-2 map-pin package paw phone-call
                      pill school shirt soup stethoscope tent tool tools-kitchen-2 tree truck-delivery user users users-group
                      wheelchair wifi world].freeze

    def self.icons
      DEFAULT_ICONS.merge(FacilityTypeColor.icon_overrides)
    end
  end

  def facility_type
    FacilityType.new(read_attribute("facility_type"))
  end

  def self.facility_type(facility_type)
    FacilityType.label(facility_type)
  end

  def dc_more
    YesNo.new(read_attribute("dc_more"))
  end

  def loading_dock
    YesNo.new(read_attribute("loading_dock"))
  end

  def forklift
    YesNo.new(read_attribute("forklift"))
  end

  def sensitive_access?(attr)
    [ :mgt_contact, :supply_contact, :mgt_phone, :supply_phone, :other_contacts, :email ].include?(attr.to_sym)
  end

  def trust_user?(user)
    self.users.include?(user)
  end

  def mgt_phone(user)
    sensitive_access("mgt_phone", user)
  end

  def supply_phone(user)
    sensitive_access("supply_phone", user)
  end

  def mgt_contact(user)
    sensitive_access("mgt_contact", user)
  end

  def supply_contact(user)
    sensitive_access("supply_contact", user)
  end

  def other_contacts(user)
    sensitive_access("other_contacts", user)
  end

  def email(user)
    sensitive_access("email", user)
  end

  def allowed_write?(user)
    user and (user.priv_write or users.include?(user))
  end

  private

  # Used by Archivable#purge!.
  def delete_dependents
    Condition.where(shelter_id: id).delete_all
    users.clear
    resources.clear
    campaign_memberships.delete_all
  end
end
