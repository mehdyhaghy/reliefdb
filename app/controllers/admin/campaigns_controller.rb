# Admin management of campaigns and their facilities.
module Admin
  class CampaignsController < ApplicationController
    PER_PAGE = 50

    # Sortable columns: SQL expression, blank test (nil when never blank) and first-click direction.
    LAST_ACTIVITY_SQL = "(SELECT MAX(campaign_memberships.updated_at) FROM campaign_memberships WHERE campaign_memberships.campaign_id = campaigns.id)".freeze
    FACILITY_COUNT_SQL = "(SELECT COUNT(*) FROM campaign_memberships INNER JOIN shelters ON shelters.id = campaign_memberships.shelter_id " \
                         "WHERE campaign_memberships.campaign_id = campaigns.id AND shelters.archived_at IS NULL)".freeze
    SORTS = {
      "name" => { sql: ApplicationRecord.blank_last_sort("campaigns.name"), blank: nil, dir: "asc" },
      "status" => { sql: "campaigns.status", blank: nil, dir: "asc" },
      "facilities" => { sql: FACILITY_COUNT_SQL, blank: nil, dir: "desc" },
      "started" => { sql: "campaigns.started_on", blank: "campaigns.started_on IS NULL", dir: "desc" },
      "activity" => { sql: LAST_ACTIVITY_SQL, blank: "#{LAST_ACTIVITY_SQL} IS NULL", dir: "desc" }
    }.freeze
    # Every allowed ORDER BY: blanks stay last both ways; newest start, then name, break ties.
    SORT_ORDERS = SORTS.each_with_object({}) do |(key, sort), orders|
      { "asc" => "ASC", "desc" => "DESC" }.each do |dir, sql_dir|
        order = [ sort[:blank], "#{sort[:sql]} #{sql_dir}", ("campaigns.started_on DESC NULLS LAST" unless key == "started"), ("LOWER(campaigns.name) ASC" unless key == "name") ]
        orders[[ key, dir ]] = order.compact.map { |part| Arel.sql(part) }.freeze
      end
    end.freeze

    # Facilities the bulk finder lists at most (bug bash 261204-003).
    MAX_CANDIDATES = 200

    before_action :load_campaign, only: [ :edit, :update, :destroy, :add_facility, :add_facilities, :remove_facility ]
    helper_method :campaigns_back_path

    def index
      @sort = SORTS.key?(params[:sort]) ? params[:sort] : "activity"
      @dir = %w[asc desc].include?(params[:dir]) ? params[:dir] : SORTS[@sort][:dir]
      @status = params[:status].presence_in(Campaign::STATUSES.keys)
      searched = search_term.present? ? Campaign.where("campaigns.name ILIKE ?", "%#{Campaign.sanitize_sql_like(search_term)}%") : Campaign.all
      @status_counts = searched.group(:status).count
      scope = @status ? searched.where(status: @status) : searched
      @total = scope.count
      @pages = [ (@total / PER_PAGE.to_f).ceil, 1 ].max
      @page = params[:page].to_i.clamp(1, @pages)
      @campaigns = scope.order(*SORT_ORDERS.fetch([ @sort, @dir ])).offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
      @counts = CampaignMembership.joins(:shelter).where(campaign_id: @campaigns.map(&:id)).group(:campaign_id).count
      @activity = CampaignMembership.where(campaign_id: @campaigns.map(&:id)).group(:campaign_id).maximum(:updated_at)
    end

    def new
      @campaign = Campaign.new(status: "active", started_on: Date.current)
    end

    def create
      @campaign = Campaign.new(campaign_params)
      @campaign.updated_by_id = current_user.id
      @similar = params[:create_anyway].present? ? [] : Campaign.similar_to(@campaign.name)
      if @similar.any?
        render :new, status: :unprocessable_entity
      elsif @campaign.save
        redirect_to edit_admin_campaign_path(@campaign), notice: I18n.t("admin.flash.campaign_created")
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      @memberships = @campaign.memberships.includes(:shelter).joins(:shelter).order("shelters.name").limit(500).to_a
      find_candidates if current_user.priv_admin
    end

    def update
      @campaign.assign_attributes(campaign_params)
      @campaign.updated_by_id = current_user.id
      if @campaign.save
        redirect_to edit_admin_campaign_path(@campaign), notice: I18n.t("admin.flash.campaign_saved")
      else
        @memberships = @campaign.memberships.includes(:shelter).limit(500).to_a
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      name = @campaign.name
      @campaign.destroy!
      redirect_to admin_campaigns_path, notice: I18n.t("admin.flash.campaign_deleted", name: name)
    end

    def add_facility
      shelter = Shelter.find_by(id: params[:shelter_id].to_s[/\d+/])
      if shelter
        @campaign.memberships.find_or_create_by!(shelter: shelter)
        redirect_to edit_admin_campaign_path(@campaign), notice: I18n.t("admin.flash.campaign_facility_added", name: shelter.name)
      else
        redirect_to edit_admin_campaign_path(@campaign), alert: I18n.t("admin.flash.campaign_facility_missing")
      end
    end

    # Admins add many facilities at once: find them, tick them, add them (bug bash 261204-003).
    def add_facilities
      ids = Array(params[:shelter_ids]).map { |id| id.to_s[/\A\d+\z/] }.compact.uniq
      have = @campaign.memberships.where(shelter_id: ids).pluck(:shelter_id)
      added = Shelter.where(id: ids - have.map(&:to_s)).find_each.count { |shelter| @campaign.memberships.create!(shelter: shelter) }
      redirect_to edit_admin_campaign_path(@campaign, find: params[:find].presence, anchor: "bulk-add-heading"),
                  **(added.zero? ? { alert: I18n.t("admin.flash.campaign_facilities_none") } : { notice: I18n.t("admin.flash.campaign_facilities_added", count: added) })
    end

    def remove_facility
      membership = @campaign.memberships.find(params[:membership_id])
      membership.destroy!
      redirect_to edit_admin_campaign_path(@campaign), notice: I18n.t("admin.flash.campaign_facility_removed", name: membership.shelter.name)
    end

    private

    # Editors without admin access go back to the public Campaigns page (bug bash 261023-001).
    def campaigns_back_path
      current_user.priv_admin ? admin_campaigns_path : campaigns_path
    end

    # Facilities not in the campaign yet that match the search: words like the Facilities list
    # search, or a list of facility IDs ("355, 410 512").
    def find_candidates
      @find = params[:find].to_s.strip.first(2000)
      return if @find.blank?
      ids = @find.scan(/\d+/) if @find.match?(/\A[\d\s,;#]+\z/)
      scope = ids ? Shelter.where(id: ids) : Shelter.where(*FacilityTextSearch.condition(@find.first(200)))
      scope = scope.where.not(id: @campaign.memberships.select(:shelter_id))
      @candidate_total = scope.count
      @candidates = scope.order(Arel.sql("LOWER(shelters.name)"), :id).limit(MAX_CANDIDATES).to_a
    end

    def search_term
      @search_term ||= params[:q].to_s.strip.first(100)
    end

    def load_campaign
      @campaign = Campaign.find_by!(slug: params[:id].to_s)
    end

    def campaign_params
      params.require(:campaign).permit(:name, :description, :status, :started_on, :ended_on, :network, :editors_only)
    end
  end
end
