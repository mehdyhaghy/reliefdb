# Facility managers add their facility to a campaign or leave it.
class CampaignMembershipsController < ApplicationController
  before_action :load_shelter

  def create
    # The list starts on a blank "Choose a campaign" option, so a stray click adds nothing.
    if params[:campaign_id].blank?
      return redirect_to(shelter_path(@shelter, anchor: "campaigns-heading"), alert: t("shelters.show.choose_campaign_first"))
    end
    campaign = Campaign.joinable.visible_to(current_user).find(params[:campaign_id])
    membership = @shelter.campaign_memberships.find_or_initialize_by(campaign: campaign)
    membership.notes = params[:notes].to_s.strip.first(2000).presence if params.key?(:notes)
    membership.save!
    redirect_to shelter_path(@shelter, anchor: "campaigns-heading"), notice: "Added to #{campaign.name}."
  end

  def destroy
    membership = @shelter.campaign_memberships.find(params[:id])
    membership.destroy!
    redirect_to shelter_path(@shelter, anchor: "campaigns-heading"), notice: "Removed from #{membership.campaign.name}."
  end

  private

  def load_shelter
    @shelter = Shelter.find(params[:shelter_id])
    render_forbidden(@shelter) unless can_manage_shelter?(@shelter.id)
  end
end
