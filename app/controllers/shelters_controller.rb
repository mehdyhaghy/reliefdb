class SheltersController < ApplicationController
  include TableController

  rate_limit to: 20, within: 1.minute, only: :check_address, with: -> { render json: { error: t("map.errors.too_many_requests") }, status: :too_many_requests }

  # cache_sweeper is deprecated in modern Rails


  def index
    list
  end

  def self.default_hidecols
    [ 11, 12, 13, 14 ]
  end
  def self.tableid
    "shelter_list"
  end
  def self.hidecolname
    "shelters_hidecols"
  end
  def self.cols
    [ "Name", "Org", "Main Phone", "State", "Region", "County", "Town", "Map", "Status", "Update", "Cond Upd", "Hours", "Address", "DC?", "Space" ]
  end
  def self.sortclass
    Shelter
  end

  def list
    redirect_to controller: "facilities", action: "list"
  end

  def show
    begin
      # Admins can open an archived facility from the archive to check it before restoring it.
      @shelter = (current_user&.priv_admin ? Shelter.with_archived : Shelter).find(params[:id])
      # Closed facilities are hidden from the public; signed-in users can still open them (bug bash 261018-012).
      raise ActiveRecord::RecordNotFound if @shelter.closed? && !current_user
    rescue
      flash[:notice] = t("shelters.controller.invalid_id")
      redirect_to controller: "facilities", action: "list"
      return
    end
    @title = t("shelters.controller.title_show", name: @shelter.name)
    # After the map lookup the page reloads with ?placed=1: a toast that hides itself (bug bash 261019-009).
    flash.now[:notice] = t("shelters.show.lookup_placed") if params[:placed] && @shelter.map_lookup_state == "placed" && can_manage_shelter?(@shelter.id)
    # Load functionality removed
    @loads_in = []
    @loads_out = []
    store_location
  end

  def new
    @shelter = Shelter.new
    @title = t("shelters.controller.title_new")
    @shelter.status = 0
    @shelter.country = visitor_country
    @shelter.dc_more = 0
    @shelter.facility_type = 0
    @shelter.loading_dock = 0
    @shelter.forklift = 0
    @shelter.pallet_jack = 0
    @shelter.is_fee_required = "N/A"
    prefill_from_suggestion
    render action: "new"
  end

  def create
    @shelter = Shelter.new()
    @shelter.set_updated_by current_user
    @shelter.users << current_user
    if @shelter.update(shelter_params)
      # A facility added from a visitor's suggestion closes that suggestion (bug bash 261011-72).
      OrgSuggestion.organizations.find_by(id: params[:suggestion_id])&.update(status: "done") if current_user.priv_admin && params[:suggestion_id].present?
      flash[:notice] = t("shelters.controller.created")
      redirect_to action: "show", id: @shelter.id
    else
      render action: "new"
    end
  end

  def edit
    @shelter = Shelter.find(params[:id])
    @title = t("shelters.controller.title_edit", name: @shelter.name)
    render action: "edit"
  end

  def update
    @shelter = Shelter.find(params[:id])
    @shelter.set_updated_by current_user
    if @shelter.update(shelter_params)
      flash[:notice] = t("shelters.controller.updated")
      redirect_to action: "show", id: @shelter
    else
      render action: "edit", retry: true
    end
  end

  # "Find on map" in the form: places matching the typed address, to pick before saving (JSON).
  def check_address
    candidates = AddressCheck.new(params.permit(*Shelter::ADDRESS_FIELDS)).candidates
    render json: { candidates: candidates.map(&:to_h) }
  end

  # The background map lookup after a save, polled by the facility page (bug bash 261019-009).
  def map_status
    shelter = Shelter.find(params[:id])
    render json: { state: shelter.map_lookup_state }
  end

  # "Try again" after a failed map lookup.
  def relocate
    shelter = Shelter.find(params[:id])
    shelter.regeocode unless shelter.nationwide?
    redirect_to action: "show", id: shelter
  end

  def quickedit
    @shelter = Shelter.find(params[:id])
    @needs = Need.joins(:item).includes(:item).where(shelter_id: @shelter.id).order("upper(items.name)").to_a
    @surpluses = Surplus.joins(:item).includes(:item).where(shelter_id: @shelter.id).order("upper(items.name)").to_a
    # Store only IDs to avoid large session data - full objects will be reloaded as needed
    session[:quick_edit_ids] = (@needs + @surpluses).map(&:id)
    @title = t("shelters.controller.title_quickedit", name: @shelter.name)
    render action: "quickedit"
  end

  def quickupdate
    @shelter = Shelter.find(params[:id])
    @shelter.update_cond(current_user)
    params.fetch(:conditions, {}).each do |id, raw_attrs|
      condattrs = raw_attrs.permit(:delete, :urgency, :qty_needed, :packaged_as, :can_buy_local, :surplus_individual)
      begin
        condition = Condition.find(id)
      rescue
        next
      end
      if not @shelter.conditions.include?(condition)
        next
      end
      # Since we know it's our condition, we can assume permission issues were handled correctly
      # via shelter controller/action checking
      if condattrs[:delete]
        condition.destroy()
      else
        # Check if this was one of the conditions we were editing
        if session[:quick_edit_ids] && session[:quick_edit_ids].include?(id.to_i)
          # Get the original attributes to check for changes
          oldattrs = condition.attributes.dup
          # Apply the new attributes temporarily to compare
          temp_condition = condition.dup
          temp_condition.attributes = condattrs
          # Skip update if no actual changes
          if temp_condition.attributes == oldattrs
            next
          end
        end
        condition.set_updated_by current_user
        if condition.update(condattrs)
          flash[:notice] = t("shelters.controller.condition_updated")
        else
          flash[:notice] = t("shelters.controller.condition_error")
          redirect_to action: "show", id: @shelter
          return
        end
      end
    end
    session[:quick_edit_ids] = nil
    redirect_to action: "show", id: @shelter
  end

  # Admin only: archives the facility (hidden from the site until brought back online).
  def destroy
    shelter = Shelter.find(params[:id])
    shelter.archive!(current_user)
    redirect_to({ controller: "/facilities", action: "list" }, notice: t("shelters.controller.archived", name: shelter.name))
  end


  # Admins adding a suggested organization start from what the visitor sent.
  def prefill_from_suggestion
    return unless current_user&.priv_admin && (@suggestion = OrgSuggestion.organizations.find_by(id: params[:suggestion]))
    city, state = @suggestion.place.to_s.split(",").map(&:strip)
    @shelter.name = @suggestion.name
    @shelter.website = @suggestion.website
    @shelter.town = city
    @shelter.state = state if Country::US_STATES.include?(state.to_s.upcase)
    @shelter.mission = @suggestion.details
    @shelter.info_source = t("shelters.controller.suggested_source", date: l(@suggestion.created_at.to_date))
  end

  private

  def shelter_params
    params.require(:shelter).permit(:address, :latitude, :longitude, :areas_served, :capacity, :cat_notes, :client_contact_address, :client_contact_email, :client_contact_name, :client_contact_phone, :clients_must_bring, :country, :current_population, :dc_more, :dc_population, :dc_shelters, :eligibility, :email, :facility_type, :fee_amount, :fee_explanation, :fee_is_for, :forklift, :hours, :info_source, :is_fee_required, :loading_dock, :main_phone, :make_payable_to, :mgt_contact, :mgt_phone, :mission, :name, :notes, :organization, :other_contacts, :public_email, :pallet_jack, :parish, :payment_forms, :planned_enddate, :region, :state, :status, :supply_contact, :supply_phone, :temp_perm, :temp_perm_explanation, :town, :txt_resources, :waiting_list, :waiting_list_explanation, :website, :workers, :zip, :nationwide_choice,
                                    :position_source, :position_precision)
  end
end
