module CampaignsHelper
  # When a campaign last changed: the latest edit to an open facility taking part, or the latest
  # facility joining it (bug bash 261016-024). One query per page, for every campaign card.
  def campaign_updated_on(campaign)
    @campaign_updated_on ||= Campaign.last_updated
    @campaign_updated_on[campaign.id]&.to_date
  end

  # "Convoy of Hope Network", or the name alone when it already says network (bug bash 261017-015).
  def network_title(campaign)
    campaign.name.match?(/\bnetworks?\z/i) ? campaign.name : t("campaigns.network_name", name: campaign.name)
  end
end
