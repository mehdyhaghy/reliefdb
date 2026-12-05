# Turns a list's filters (search, column filters, facility-type and item choices) into
# the map's own parameters, so "View on map" shows the same facilities.
class MapFilters
  MAX_STATES = 10

  def self.from_list(params)
    model = JSON.parse(params[:grid_filters].to_s.presence || "{}") rescue {}
    model = {} unless model.is_a?(Hash)
    states = values(model["shelters.state"]).first(MAX_STATES)
    type_names = values(model["shelters.facility_type"])
    type_names = selected_types(params[:types]) if type_names.empty?
    item = values(model["items.name as item_name"]).first
    item ||= Item.where(id: params[:item_ids].to_s.split(",").first(1)).pick(:name) if params[:item_ids].present?
    country = values(model["shelters.country"]).first.to_s.upcase
    {
      q: params[:q].presence,
      close: ("1" if params[:close].to_s == "1"),
      # The map starts on the list's country, and keeps its campaign (bug bash 261011-103).
      country: (country if Country::NAMES.key?(country)),
      campaign: params[:campaign].presence,
      state: states.join(",").presence,
      town: values(model["shelters.town"]).first,
      item: item,
      # The Availability/Needs list's Category column and Available/Needed choice (bug bash 261016-030).
      category: values(model["categories.name"]).first,
      kind: params[:avail_need].presence_in(%w[Surplus Need]),
      type: (type_id(type_names.first) if type_names.one?)
    }.compact
  end

  # "View list" from the map: the list (facilities, or availability/needs for an item) with the
  # map's search, country, state, city, type and item as the list's own filters.
  def self.to_list(params)
    model = {}
    states = params[:state].to_s.split(",").map(&:strip).reject(&:blank?).first(2)
    model["shelters.state"] = text_filter(states, "equals") if states.any?
    model["shelters.town"] = text_filter([ params[:town].to_s.strip.first(100) ], "contains") if params[:town].present?
    country = params[:country].to_s.upcase
    model["shelters.country"] = text_filter([ country ], "equals") if Country::NAMES.key?(country)
    type = Shelter::FacilityType.levels[params[:type].to_i] if params[:type].to_s.match?(/\A\d+\z/)
    kind = params[:kind].presence_in(%w[Surplus Need])
    close = ("1" if params[:close].to_s == "1")
    if params[:item].present? || params[:category].present? || kind
      model["items.name as item_name"] = text_filter([ params[:item].to_s.strip.first(100) ], "contains") if params[:item].present?
      model["categories.name"] = text_filter([ params[:category].to_s.strip.first(100) ], "contains") if params[:category].present?
      model["shelters.facility_type"] = text_filter([ type ], "equals") if type
      return { controller: "/conditions", action: (kind ? "list" : "listall"), avail_need: kind, q: params[:q].to_s.strip.first(100).presence, close: close,
               grid_filters: (model.to_json if model.any?) }.compact
    end
    { controller: "/facilities", action: "list", q: params[:q].to_s.strip.first(100).presence, close: close,
      grid_filters: (model.to_json if model.any?), types_submitted: ("1" if type), types: ({ type => "1" } if type) }.compact
  end

  def self.text_filter(values, type)
    conditions = values.map { |value| { "filterType" => "text", "type" => type, "filter" => value } }
    conditions.one? ? conditions.first : { "filterType" => "text", "operator" => "OR", "conditions" => conditions }
  end

  # Typed values of an equals/contains column filter, including "A OR B".
  def self.values(filter)
    return [] unless filter.is_a?(Hash)
    conditions = filter["conditions"].is_a?(Array) ? (filter["operator"] == "OR" ? filter["conditions"] : []) : [ filter ]
    conditions.select { |c| c.is_a?(Hash) && %w[equals contains].include?(c["type"]) }
              .map { |c| c["filter"].to_s.strip.first(100) }.reject(&:blank?)
  end

  def self.selected_types(types)
    return [] unless types.respond_to?(:to_unsafe_h)
    types.to_unsafe_h.select { |_, value| value == "1" }.keys
  end

  def self.type_id(name)
    Shelter::FacilityType.levels.find { |_, label| label.casecmp?(name.to_s) }&.first
  end
end
