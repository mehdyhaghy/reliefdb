module CampaignsHelper
  # When a campaign last changed: the latest edit to an open facility taking part, or the latest
  # facility joining it (bug bash 261016-024). One query per page, for every campaign card.
  # The home page's recent campaigns: the same for every visitor of a kind, so it is kept a
  # minute instead of running its queries on every home page load. Coordinators also see
  # editors-only campaigns, so they get their own copy.
  RECENT_CAMPAIGNS_TTL = 1.minute

  def recent_campaigns_summary
    coordinator = Item.coordinator?(current_user)
    summary = Rails.cache.fetch([ "home/recent_campaigns/v1", coordinator ], expires_in: RECENT_CAMPAIGNS_TTL) do
      visible = Campaign.visible_to(current_user)
      ids = visible.causes.by_recent_activity.limit(4).pluck(:id)
      { ids: ids,
        counts: CampaignMembership.joins(:shelter).merge(Shelter.not_closed).where(campaign_id: ids).group(:campaign_id).count,
        updated: Campaign.last_updated.slice(*ids),
        networks: visible.networks.exists? }
    end
    campaigns = Campaign.where(id: summary[:ids]).index_by(&:id).values_at(*summary[:ids]).compact
    @campaign_updated_on = summary[:updated]
    summary.merge(campaigns: campaigns)
  end

  def campaign_updated_on(campaign)
    @campaign_updated_on ||= Campaign.last_updated
    @campaign_updated_on[campaign.id]&.to_date
  end

  # "Convoy of Hope Network", or the name alone when it already says network (bug bash 261017-015).
  def network_title(campaign)
    campaign.name.match?(/\bnetworks?\z/i) ? campaign.name : t("campaigns.network_name", name: campaign.name)
  end
end
