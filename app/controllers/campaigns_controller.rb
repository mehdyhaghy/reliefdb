# Public lists of campaigns (disaster responses and causes) and of networks, and their facilities.
class CampaignsController < ApplicationController
  # Facilities listed on a campaign page; the rest are on the Facilities list for the campaign.
  MAX_LISTED = 2000
  # Campaigns listed in each column before its "More" section.
  RECENT = 12
  rate_limit to: 10, within: 1.minute, only: :show, if: -> { request.format.pdf? },
             with: -> { head :too_many_requests }

  TYPES = %w[disasters ongoing].freeze
  # Addresses of campaigns merged into another (bug bash 261018-006), to the one that stays.
  MOVED = { "umcor-united-methodist-committee-on-relief" => "umcor-relief-network",
            "umcor-relief-network-this-org-is-part-of-the-network" => "umcor-relief-network" }.freeze

  def index
    # Two columns: disasters by when their first facility joined, ongoing causes by latest activity.
    # ?type= lists only one kind (bug bash 261015-07, 08). Networks have their own page (bug bash 261017-013).
    return redirect_to networks_path, status: :moved_permanently if params[:type] == "networks"
    @type = params[:type].presence_in(TYPES)
    @title = @type ? t("campaigns.index.#{@type}") : t("campaigns.index.heading")
    visible = Campaign.visible_to(current_user).causes
    # Search by name or description, as on Networks (bug bash 261020-004).
    @query = params[:q].to_s.strip.first(100)
    if @query.present?
      term = "%#{Campaign.sanitize_sql_like(@query)}%"
      visible = visible.where("campaigns.name ILIKE :term OR campaigns.description ILIKE :term", term: term)
    end
    shown = ->(kind) { @type.nil? || @type == kind }
    disasters = shown.("disasters") ? visible.where.not(status: "ongoing").by_first_joined.to_a : []
    # Current disasters first, then past (archived) ones, each still by first joined.
    @past_disasters, @disasters = disasters.partition(&:past?)
    @ongoing = shown.("ongoing") ? visible.where(status: "ongoing").by_recent_activity.to_a : []
    @counts = CampaignMembership.joins(:shelter).merge(Shelter.not_closed).group(:campaign_id).count
    # Or each list by last updated, newest first, as on the cards (bug bash 261123-002).
    @sort = params[:sort] == "updated" ? "updated" : nil
    return unless @sort
    updated = Campaign.last_updated
    @disasters, @past_disasters, @ongoing = [ @disasters, @past_disasters, @ongoing ].map { |list| Campaign.sort_by_updated(list, updated) }
  end

  # Networks in alphabetical order, never marked past: an old network is a mature one, and it can
  # get a new branch any time (bug bash 261017-013). The search matches the name or description.
  def networks
    @title = t("campaigns.networks.heading")
    @query = params[:q].to_s.strip.first(100)
    scope = Campaign.visible_to(current_user).networks.order(Arel.sql("LOWER(campaigns.name)"))
    if @query.present?
      term = "%#{Campaign.sanitize_sql_like(@query)}%"
      scope = scope.where("campaigns.name ILIKE :term OR campaigns.description ILIKE :term", term: term)
    end
    @networks = scope.to_a
    @counts = CampaignMembership.joins(:shelter).merge(Shelter.not_closed).where(campaign_id: @networks.map(&:id)).group(:campaign_id).count
    # By name, or by last updated as on the cards (bug bash 261019-010); never-updated ones last.
    @sort = params[:sort] == "updated" ? "updated" : "name"
    return unless @sort == "updated"
    @networks = Campaign.sort_by_updated(@networks)
  end

  def show
    if (moved = MOVED[params[:id].to_s]) && !Campaign.exists?(slug: params[:id].to_s)
      return redirect_to campaign_path(moved, format: params[:format]), status: :moved_permanently
    end
    @campaign = Campaign.visible_to(current_user).find_by!(slug: params[:id].to_s)
    @title = @campaign.name
    return send_resource_guide if request.format.pdf?
    scope = @campaign.memberships.joins(:shelter).includes(:shelter)
    scope = scope.where.not(shelters: { facility_type: MapController::PRIVATE_TYPES }) unless current_user&.priv_read_sensitive || current_user&.priv_admin
    scope = scope.merge(Shelter.not_closed) unless show_closed?
    @total = scope.count
    # One table like the Facilities list (bug bash 261015-01); the grid pages and sorts it.
    @memberships = scope.order(Arel.sql("campaign_memberships.updated_at DESC, shelters.name")).limit(MAX_LISTED).to_a
    # A map of every mapped facility taking part, beside the title (bug bash 261011-112, 261015-01).
    @map_points = scope.where.not(shelters: { latitude: nil, longitude: nil })
                       .pluck("shelters.id", "shelters.latitude", "shelters.longitude", "shelters.name", "shelters.town", "shelters.state")
                       .map { |id, lat, lng, name, town, state| [ lat.to_f, lng.to_f, name.to_s.strip, shelter_path(id), [ town, state ].map { |v| v.to_s.strip }.reject(&:blank?).join(", ") ] }
  end

  private

  # Printable guide of the campaign's open facilities (closed and private ones are left out),
  # each printed in full (up to 2,000, the most recently updated).
  def send_resource_guide
    facilities = @campaign.facilities.not_closed.order(Arel.sql("shelters.updated_at DESC NULLS LAST"), :id)
    # The printed guide is English only for now, so its title and status are too.
    pdf = I18n.with_locale(:en) do
      ResourceGuidePdf.new(facilities, title: t("campaigns.show.resource_guide_title", name: @campaign.name), subtitle: @campaign.status_label).render
    end
    send_data pdf, filename: "#{@campaign.slug}-resource-guide-#{Date.current.iso8601}.pdf", type: "application/pdf", disposition: "inline"
  end
end
