# Read-only search over what the public site shows an anonymous visitor: open facilities
# (no private households or internal records) and their public needs and availability,
# nearest first when a place is given. Used by the public JSON API and the WebMCP tools.
class PublicResourceSearch
  DEFAULT_LIMIT = 10
  MAX_LIMIT = 25
  MAX_ITEMS_PER_FACILITY = 50
  # A facility's own details list everything up to this many of each.
  MAX_ITEMS_IN_DETAILS = 300
  METERS_PER_MILE = 1609.344
  HIDDEN = "(hidden)".freeze

  attr_reader :origin

  # origin: { lat:, lng: } or nil; base_url: the site origin for facility links.
  def initialize(origin: nil, base_url:, limit: nil)
    @origin = origin
    @base_url = base_url.to_s.chomp("/")
    @limit = (limit.presence || DEFAULT_LIMIT).to_i.clamp(1, MAX_LIMIT)
  end

  def self.type_id(value)
    return if value.blank?
    return value.to_i if value.to_s.match?(/\A\d+\z/)
    Shelter::FacilityType.levels.find { |_, name| name.casecmp?(value.to_s.strip) }&.first
  end

  def self.public_types
    Shelter::FacilityType.selectable.except(*MapController::PRIVATE_TYPES).values.sort
  end

  # Facilities matching a name, organization, city or item, nearest first.
  def facilities(query: nil, type: nil)
    scope = public_facilities
    if (term = query.to_s.strip.first(100)).present?
      scope = scope.where(*FacilityTextSearch.condition(term, items: :public))
    end
    scope = scope.where(facility_type: self.class.type_id(type)) if type.present?
    rows = nearest(scope, "shelters").limit(@limit).to_a
    items = public_conditions.where(shelter_id: rows.map(&:id)).order(Arel.sql("UPPER(items.name)")).group_by(&:shelter_id)
    rows.map { |shelter| facility(shelter).merge(conditions_for(items.fetch(shelter.id, []))) }
  end

  # Everything public about one facility, for a follow-up after a search: its full available and
  # needed lists and the public campaigns and networks it is in. nil when not public.
  def details(id)
    shelter = public_facilities.find_by(id: id.to_s[/\A\d+\z/])
    return unless shelter
    items = public_conditions.where(shelter_id: shelter.id).order(Arel.sql("UPPER(items.name)")).to_a
    campaigns = shelter.campaign_memberships.joins(:campaign).merge(Campaign.where(editors_only: false)).includes(:campaign).map do |membership|
      { name: membership.campaign.name, kind: membership.campaign.network? ? "network" : "campaign",
        url: "#{@base_url}/campaigns/#{membership.campaign.slug}", notes: text(membership.notes) }.compact
    end
    facility(shelter).merge(conditions_for(items, limit: MAX_ITEMS_IN_DETAILS)).merge(campaigns: campaigns)
  end

  # Supplies and services listed as available that match a need (item or category name).
  def availability(need:, type: nil)
    term = "%#{Condition.sanitize_sql_like(need.to_s.strip.first(100))}%"
    scope = public_conditions.where(type: "Surplus").merge(public_facilities)
                             .where("items.name ILIKE :term OR EXISTS (SELECT 1 FROM categories_items need_ci JOIN categories need_c " \
                                    "ON need_c.id = need_ci.category_id WHERE need_ci.item_id = items.id AND need_c.name ILIKE :term)", term:)
    scope = scope.where(shelters: { facility_type: self.class.type_id(type) }) if type.present?
    nearest(scope, "conditions", then_by: "conditions.updated_at DESC").limit(@limit).to_a.map do |condition|
      { item: condition.item.name.to_s.strip, quantity: quantity(condition), notes: text(condition.notes),
        updated: condition.updated_at&.to_date&.iso8601, facility: facility(condition.shelter, distance: condition[:distance]) }.compact
    end
  end

  private

  def public_facilities
    Shelter.where.not(facility_type: MapController::PRIVATE_TYPES).where("COALESCE(shelters.status, 0) != ?", MapController::CLOSED)
  end

  def public_conditions
    Condition.joins(:shelter, :item).preload(:item, :shelter).merge(Item.public_only).merge(Item.without_coordination)
  end

  def nearest(scope, table, then_by: "shelters.updated_at DESC NULLS LAST")
    if origin
      scope.where.not(shelters: { latitude: nil }).where.not(shelters: { longitude: nil })
           .select("#{table}.*", "#{Shelter.distance_sql(origin[:lat], origin[:lng])} AS distance")
           .order(Arel.sql("distance ASC"), Arel.sql(then_by))
    else
      scope.order(Arel.sql(then_by))
    end
  end

  def facility(shelter, distance: shelter[:distance])
    {
      id: shelter.id, name: shelter.name.to_s.strip, url: "#{@base_url}/shelters/#{shelter.id}",
      type: shelter.facility_type.name, status: Shelter::Status.levels[shelter.read_attribute(:status).to_i],
      distance_miles: (distance.to_f / METERS_PER_MILE).round(1).then { |miles| miles if distance },
      distance_km: ((distance.to_f / 1000).round(1) if distance),
      organization: text(shelter.organization), address: text(shelter.mailing_address_without_name),
      city: text(shelter.town), county: text(shelter.parish), state: text(shelter.state), country: shelter.country_name,
      region: text(shelter.region),
      location: location(shelter),
      phone: public(shelter, "main_phone"), email: public(shelter, "email"), website: shelter.website,
      hours: public(shelter, "hours"), mission: text(shelter.mission), areas_served: text(shelter.areas_served),
      eligibility: text(shelter.eligibility), fee: fee(shelter), fee_details: text(shelter.fee_explanation),
      payment_accepted: text(shelter.payment_forms), clients_must_bring: text(shelter.clients_must_bring),
      client_contact: { name: text(shelter.client_contact_name), address: text(shelter.client_contact_address),
                        phone: text(shelter.client_contact_phone), email: text(shelter.client_contact_email) }.compact.presence,
      checks_payable_to: public(shelter, "make_payable_to"), notes: public(shelter, "notes"),
      updated: shelter.updated_at&.to_date&.iso8601, needs_updated: shelter.cond_updated_at&.to_date&.iso8601
    }.compact
  end

  # Where it is, with links: this site's map opened on the facility, and OpenStreetMap and Google
  # Maps for directions. Approximate positions are the city center.
  def location(shelter)
    return unless shelter.latitude && shelter.longitude
    lat, lng = shelter.latitude.round(5), shelter.longitude.round(5)
    { lat:, lng:, approximate: shelter.approximate_location?,
      map_url: "#{@base_url}/map?#{{ facility: shelter.id, lat:, lng:, zoom: 16 }.to_query}",
      openstreetmap_url: "https://www.openstreetmap.org/?mlat=#{lat}&mlon=#{lng}#map=17/#{lat}/#{lng}",
      google_maps_url: "https://www.google.com/maps/search/?api=1&query=#{lat},#{lng}" }
  end

  def conditions_for(conditions, limit: MAX_ITEMS_PER_FACILITY)
    available = conditions.select { |condition| condition[:type] == "Surplus" }
    needed = conditions.select { |condition| condition[:type] == "Need" }
    { available: available.first(limit).map { |condition| item(condition) },
      needed: needed.first(limit).map { |condition| item(condition).merge(urgency: Need::Urgency.new(condition[:urgency]).name.presence).compact } }
  end

  def item(condition)
    { item: condition.item.name.to_s.strip, quantity: quantity(condition), notes: text(condition.notes),
      updated: condition.updated_at&.to_date&.iso8601 }.compact
  end

  def quantity(condition)
    value = (condition[:type] == "Need" ? condition.need_qty : condition.avail_qty).to_s.strip
    value unless value.blank? || %w[Needed Available].include?(value)
  end

  def fee(shelter)
    case shelter.is_fee_required
    when "Yes" then [ "Yes", (format("$%.2f", shelter.fee_amount) if shelter.fee_amount), (shelter.fee_is_for.presence && "includes #{shelter.fee_is_for}") ].compact.join(" - ")
    when "N/A", nil, "" then nil
    else shelter.is_fee_required
    end
  end

  def public(shelter, field)
    value = shelter.access(field, nil)
    text(value) unless value.to_s.strip == HIDDEN
  end

  def text(value)
    CGI.unescapeHTML(ActionController::Base.helpers.strip_tags(value.to_s)).gsub(/\r\n?/, "\n").strip.presence
  end
end
