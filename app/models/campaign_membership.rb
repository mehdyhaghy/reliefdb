# A facility taking part in a campaign.
class CampaignMembership < ApplicationRecord
  # Store real UTF-8 characters: decode HTML character codes and repair legacy encoding damage.
  normalizes(*TextEncodingRepair.columns_for("CampaignMembership"), with: ->(value) { TextEncodingRepair.repair(value) })
  belongs_to :campaign, touch: true
  belongs_to :shelter

  validates :shelter_id, uniqueness: { scope: :campaign_id }
  before_validation { self.joined_at ||= Time.current }
end
