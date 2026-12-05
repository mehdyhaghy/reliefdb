# Public facility map: OpenStreetMap tiles drawn by Leaflet; facility points as compact JSON.
class MapController < ApplicationController
  CLOSED = Shelter::CLOSED
  ITEM_MATCH_SQL = "EXISTS (SELECT 1 FROM conditions JOIN items ON items.id = conditions.item_id " \
                   "WHERE conditions.shelter_id = shelters.id AND items.archived_at IS NULL AND items.name ILIKE :like)".freeze
  INTERNAL_TYPE = 15 # "Database Training/Admin" records
  # Private households and internal training records never appear on the public map.
  PRIVATE_TYPES = [ 13, INTERNAL_TYPE ].freeze

  rate_limit to: 30, within: 1.minute, only: %i[locate reverse], with: -> { render json: { error: I18n.t("map.errors.too_many_requests") }, status: :too_many_requests }
  # Names for popups and the side list, fetched as the visitor looks around.
  DETAILS_LIMIT = 100
  rate_limit to: 240, within: 1.minute, only: :details, with: -> { render json: { error: I18n.t("map.errors.too_many_requests") }, status: :too_many_requests }
  rate_limit to: 60, within: 1.minute, only: :facilities, with: -> { render json: { error: I18n.t("map.errors.too_many_requests") }, status: :too_many_requests }

  def index
    @title = t("map.index.heading")
    @types = Shelter::FacilityType.labels(Shelter::FacilityType.selectable.except(*PRIVATE_TYPES)).sort_by { |_, label| I18n.transliterate(label) }
    # "View on map" from a list: the same facilities, in the map's own parameters.
    return redirect_to(map_path(MapFilters.from_list(params))) if params[:from_list].present?
    @campaign = Campaign.visible_to(current_user).find_by(slug: params[:campaign].to_s) if params[:campaign].present?
    kind = t("map.index.kind.#{params[:kind]}") if %w[Surplus Need].include?(params[:kind])
    @list_filters = [ params[:state], params[:town], params[:item], params[:category], kind ].map { |value| value.to_s.strip.first(100).presence }.compact
  end

  # "View list": the same facilities as a list (a campaign's own page for a campaign map).
  def list
    campaign = Campaign.visible_to(current_user).find_by(slug: params[:campaign].to_s) if params[:campaign].present?
    redirect_to(campaign ? campaign_path(campaign) : url_for(MapFilters.to_list(params)))
  end

  # Matching facilities as parallel arrays (ids, lat, lng, type, status, approx): small enough to
  # load once and cluster in the browser (Supercluster). Names come from #details when needed.
  def facilities
    # The small map over a list asks with the list's own filters (bug bash 261011-19).
    filters = params_for_points
    # The list's own search was counted when the list ran it.
    track = params[:from_list].blank?
    # Unmapped facilities are counted for the lists' small maps (bug bash 261016-025, -030).
    scope = visible_facilities(mapped: false)
    scope = scope.where(facility_type: Integer(filters[:type])) if filters[:type].to_s.match?(/\A\d+\z/)
    if filters[:campaign].present? && (campaign = Campaign.visible_to(current_user).find_by(slug: filters[:campaign].to_s))
      scope = scope.where(id: campaign.memberships.select(:shelter_id))
    end
    states = filters[:state].to_s.split(",").map { |state| state.strip.upcase }.reject(&:blank?).first(MapFilters::MAX_STATES)
    scope = scope.where("UPPER(TRIM(shelters.state)) IN (?)", states) if states.any?
    scope = scope.where("shelters.town ILIKE ?", "%#{Shelter.sanitize_sql_like(filters[:town].to_s.strip.first(100))}%") if filters[:town].present?
    # A list's Country column filter limits its small map; the big map only starts there.
    scope = scope.where("UPPER(shelters.country) = ?", filters[:country]) if !track && filters[:country].present?
    # "My facilities": the small map shows only the signed-in user's own.
    mine = !track && params[:show_only_my] == "1" && current_user
    scope = scope.where(id: current_user.shelters.select(:id)) if mine
    if filters[:item].present?
      item_sql = Category.show_internal?(current_user) ? ITEM_MATCH_SQL : ITEM_MATCH_SQL.sub("items.name ILIKE :like)", "items.name ILIKE :like AND items.id NOT IN (#{Item::INTERNAL_ONLY_IDS_SQL}))")
      scope = scope.where(item_sql, like: "%#{Shelter.sanitize_sql_like(filters[:item].to_s.strip.first(100))}%")
    end
    if filters[:category].present? || filters[:kind].present?
      category = filters[:category].to_s.strip.first(100)
      scope = scope.where(listed_condition_sql(filters[:kind], category.present?), category: "%#{Shelter.sanitize_sql_like(category)}%")
    end
    if (place = Shelter.town_and_state_sql(filters[:q].to_s.strip.first(100)))
      SearchTerm.track("map", filters[:q].to_s.strip.first(100)) if track
      scope = scope.where(place) # "Ayer, MA"
    elsif (term = filters[:q].to_s.strip.first(100)).present?
      SearchTerm.track("map", term) if track
      term, corrected = SearchCorrection.resolve(term) if close_spellings?(filters)
      # Every word in the name, organization, city, country or a listed item's name.
      scope = scope.where(*FacilityTextSearch.condition(term, items: Category.show_internal?(current_user) ? :all : :public))
    end
    cache_key = [ "map-points/v3", filters.permit(:q, :close, :type, :campaign, :state, :town, :item, :country, :category, :kind).to_h.sort, track, (current_user.id if mine), include_closed?, sees_private?,
                 Category.show_internal?(current_user), I18n.locale, Shelter.maximum(:updated_at)&.to_i, Shelter.count ]
    # Browsers keep the points and ask again only when a facility has changed (ETag). The type
    # names are in the page's language, which is in the address (/es), so the URL differs per language;
    # signed-in views differ by cookie.
    response.headers["Vary"] = "Cookie"
    expires_in(5.minutes, public: !current_user)
    return unless stale?(etag: cache_key, public: !current_user)
    json = Rails.cache.fetch(cache_key, expires_in: 1.hour) do
      rows = scope.merge(mapped_facilities).pluck(:id, :latitude, :longitude, :facility_type, :status, :geocode_precision)
      unmapped = track ? 0 : scope.count - rows.size
      { ids: rows.map(&:first), lat: rows.map { |row| row[1].round(5) }, lng: rows.map { |row| row[2].round(5) },
        type: rows.map { |row| row[3].to_i }, status: rows.map { |row| row[4].to_i }, approx: rows.map { |row| %w[town region].include?(row[5]) ? 1 : 0 },
        unmapped:, corrected: (term if corrected), types: Shelter::FacilityType.labels, statuses: Shelter::Status.labels }.to_json
    end
    render json: json
  end

  # { id => [name, city, state] } for up to 100 facilities on the map.
  def details
    ids = params[:ids].to_s.split(",").filter_map { |id| Integer(id, exception: false) }.uniq.first(DETAILS_LIMIT)
    rows = visible_facilities.where(id: ids).pluck(:id, :name, :town, :state)
    expires_in(10.minutes, public: !current_user)
    render json: rows.to_h { |id, name, town, state| [ id, [ name.to_s.strip, town.to_s.strip, state.to_s.strip ] ] }
  end

  # Resolves a typed place (town, ZIP, address) to coordinates: facilities' own towns first,
  # then OpenStreetMap Nominatim (cached).
  def locate
    query = params[:q].to_s.squish.first(120)
    SearchTerm.track("map_place", query)
    return render(json: { error: t("map.errors.blank_place") }, status: :unprocessable_entity) if query.blank?
    result = PlaceLocator.locate(query, country: params[:country])
    result ? render(json: result) : render(json: { error: t("map.errors.place_not_found") }, status: :not_found)
  end

  # City and country for the visitor's own position ("Use my location").
  def reverse
    result = PlaceLocator.reverse(params[:lat], params[:lng])
    result ? render(json: result) : render(json: { error: t("map.errors.place_not_found") }, status: :not_found)
  end

  private

  def params_for_points
    return params if params[:from_list].blank?
    ActionController::Parameters.new(MapFilters.from_list(params))
  end

  def sees_private? = (current_user&.priv_read_sensitive || current_user&.priv_admin).present?

  # Closed facilities are shown to signed-in users only, on request (bug bash 261018-012).
  def include_closed? = current_user.present? && params[:closed] == "1"

  # Facilities with an availability or need (kind: "Surplus" or "Need") in a matching category.
  def listed_condition_sql(kind, category)
    kind_sql = %w[Surplus Need].include?(kind) ? "AND conditions.type = '#{kind}'" : ""
    category_sql = category ? "AND EXISTS (SELECT 1 FROM categories_items JOIN categories ON categories.id = categories_items.category_id " \
                              "WHERE categories_items.item_id = items.id AND categories.name ILIKE :category)" : ""
    "EXISTS (SELECT 1 FROM conditions JOIN items ON items.id = conditions.item_id " \
      "WHERE conditions.shelter_id = shelters.id AND items.archived_at IS NULL #{kind_sql} #{category_sql})"
  end

  def mapped_facilities = Shelter.where.not(latitude: nil).where.not(longitude: nil).where.not(latitude: 0, longitude: 0)

  # Facilities this visitor may see; only those with a map position unless mapped: false.
  def visible_facilities(mapped: true)
    scope = mapped ? mapped_facilities : Shelter.all
    scope = scope.where.not(facility_type: PRIVATE_TYPES) unless sees_private?
    include_closed? ? scope : scope.merge(Shelter.not_closed)
  end
end
