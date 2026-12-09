class FacilitiesController < ApplicationController
  before_action :normalize_filter_selections
  # The printable resource book is heavier than a page: a few per minute per visitor.
  rate_limit to: 10, within: 1.minute, only: :list, if: -> { request.format.pdf? }, with: -> { head :too_many_requests }
  # Signed-in users only, like the spreadsheet; checked before the list query runs.
  before_action :require_sign_in_for_resource_book, only: :list, if: -> { request.format.pdf? }

  helper :shelters

  def filter
    redirect_to action: "list", params: request.query_parameters.except("filters")
  end

  def list
    @state = params[:state] || "All"
    if params[:preset]
      begin
        srch = Search.find(params[:preset])
        # An item or category search belongs to availability/needs: open it there.
        return redirect_to(controller: "/conditions", action: "list", preset: srch.id) if srch.lists == %w[conditions]
        # Convert saved search data to URL parameters and redirect
        redirect_to action: "list", params: convert_search_to_params(srch.save_data)
        return
      rescue
        flash[:notice] = t("facilities.flash.search_missing")
        redirect_to action: "filter"
        return
      end
    end

    # Clear all filters - redirect to clean URL
    if params[:clear] == "true" || params[:clear] == "filter"
      redirect_to action: "list"
      return
    end

    # Set up searches dropdown for logged in users
    @searches = Search.where(user_id: current_user.id).pluck(:save_name, :id) if current_user

    @cond = [ "" ]
    @filter = ""

    # State filtering from URL parameters
    if params[:state].present? && params[:state] != "All"
      @state = params[:state]
      @filter += (@filter.length > 0 ? ", " : "") + "State: " + @state
      addcondition("(shelters.state = ?)", @state)
    end

    addcondition("shelters.parish = ?", params[:county]) if params[:county].present? && params[:county] != "All"
    # Facilities taking part in one campaign.
    if params[:campaign].present? && (@campaign = Campaign.visible_to(current_user).find_by(slug: params[:campaign].to_s))
      addcondition("shelters.id IN (SELECT shelter_id FROM campaign_memberships WHERE campaign_id = ?)", @campaign.id)
    end
    addcondition("COALESCE(shelters.status, 0) != ?", Shelter::CLOSED) unless show_closed?
    addcondition("COALESCE(shelters.facility_type, 0) != ?", 5) if params[:show_regional] == "0"
    if params[:types_submitted] == "1" || params[:types].present?
      selected_types = (params[:types] || {}).to_unsafe_h.select { |_, value| value == "1" }.keys if params[:types].respond_to?(:to_unsafe_h)
      selected_ids = Shelter::FacilityType.levels.select { |_, name| Array(selected_types).include?(name) }.keys
      addcondition("shelters.facility_type IN (?)", selected_ids) unless selected_ids.sort == Shelter::FacilityType.levels.keys.sort
    end
    # Internal training/admin records are for admins only.
    addcondition("COALESCE(shelters.facility_type, 0) != ?", MapController::INTERNAL_TYPE) unless current_user&.priv_admin
    SearchTerm.track("facilities", params[:q]) if params[:q].present? && !request.xhr? && params[:page].to_i <= 1
    if params[:q].present? && (place = Shelter.town_and_state_sql(params[:q].strip.first(100)))
      addcondition(place)
    elsif params[:q].present?
      # A small typo ("Bostn") searches for the closest known word instead, when asked for.
      query, corrected = close_spellings? ? SearchCorrection.resolve(params[:q].strip.first(100)) : [ params[:q].strip.first(100), false ]
      @corrected_search = query if corrected
      # A facility number ("804" or "#804") also finds that facility (bug bash 261016-033).
      number = params[:q].strip[/\A#?(\d{1,9})\z/, 1].to_i
      text_sql, *values = FacilityTextSearch.condition(query)
      addcondition("(#{text_sql} OR shelters.id = ?)", *values, number)
    end

    # Handle "show only my facilities" filtering
    if params[:show_only_my] == "1" && current_user
      @filter += (@filter.length > 0 ? ", " : "") + "Only My Facilities"
      addcondition("(shelters_users.shelter_id = shelters.id) AND (shelters_users.user_id = ?)", current_user.id)
    end

    GridFilters.clauses(params[:grid_filters], Facility.cols).each { |clause| addcondition(*clause) }

    # Use URL parameters for column visibility
    @fac_hidden = params.key?(:hidden) ? params[:hidden].to_s.split(",").reject(&:blank?) : Facility::DEFAULT_HIDDEN.dup
    # The first view: name, type and place, the latest update, then the website (the public goes for
    # links; Org starts hidden, in the Columns menu); the other columns follow to the right.
    leading = [ "shelters.name", "shelters.facility_type", "shelters.country", "shelters.state", "shelters.town", "shelters.updated_at", "shelters.website" ]
    @fac_columns = (leading + (Facility.cols - leading)) - @fac_hidden

    # Use URL parameters for sorting instead of session
    @current_sort = params[:sort].present? ? params[:sort].split(",") : []
    order = @current_sort.filter_map do |entry|
      field, direction = entry.split
      index = Facility.cols.index(field)
      "#{Facility.col_for_sort[index]} #{direction}" if index && %w[ASC DESC].include?(direction)
    end.join(",")
    # Most recently updated first: the most useful order during an active response.
    order = "shelters.updated_at DESC NULLS LAST, shelters.name" if order.blank?
    params[:page] = [ params[:page].to_i, 1 ].max

    # Use URL parameters for pagination instead of session
    @linesperpage = params[:linesperpage]&.to_i || 20
    @linesperpage = 500 if params[:linesperpage] == "All"
    @linesperpage = @linesperpage.clamp(1, 500)
    @offset = (params[:page].to_i - 1) * @linesperpage
    # Admins can add archived facilities ("Show archived"); trashed ones never show.
    base = show_archived? ? Shelter.with_archived : Shelter
    query = base

    # Add joins if needed
    if @cond[0].include?("shelters_users")
      query = query.joins(:users)
    end

    # Add where conditions if present
    if @cond[0].present? && @cond[0] != ""
      query = query.where(@cond)
    end

    @records = query.count
    @pages = @records.divmod(@linesperpage)[0] + (@records.divmod(@linesperpage)[1] > 0 ? 1:0)
    params[:page] = [ params[:page].to_i, [ @pages, 1 ].max ].min
    @offset = (params[:page].to_i - 1) * @linesperpage

    # Build facilities query with same conditions
    facilities_query = base

    # Add includes if needed
    if @cond[0].include?("shelters_users")
      facilities_query = facilities_query.joins(:users)
    end

    # Add where conditions if present
    if @cond[0].present? && @cond[0] != ""
      facilities_query = facilities_query.where(@cond)
    end

    # Add ordering
    if order.present?
      facilities_query = facilities_query.order(Arel.sql(order)).order(:id)
    end

    return send_list_export(facilities_query) if request.format.xlsx?
    return send_resource_book(facilities_query) if request.format.pdf?
    @facilities = facilities_query.preload(:updated_by_user, :cond_updated_by).limit(@linesperpage).offset(@offset)
  end

  # Excel download of the list as filtered and sorted on screen (signed-in users only, so
  # phone lists cannot be scraped in bulk). Contact fields follow the same privacy as the grid.
  def send_list_export(scope)
    return redirect_to(login_user_index_path, alert: t("facilities.flash.sign_in_to_download")) unless current_user
    headers = @fac_columns.flat_map do |column|
      name = Facility.col_names[Facility.cols.index(column)]
      column == "shelters.updated_at" ? [ name, t("facilities.list.updated_by") ] : [ name ]
    end
    rows = scope.preload(:updated_by_user).limit(ListSpreadsheet::MAX_ROWS).map do |facility|
      @fac_columns.flat_map do |column|
        field = column.split(".").last
        case field
        when "main_phone" then [ facility.access("main_phone", current_user).presence || t("facilities.facility_detail.not_provided") ]
        when "updated_at" then [ facility.updated_at, helpers.editor_name(facility.updated_by_user) ]
        when "cond_updated_at" then [ facility.cond_updated_at ]
        else [ facility.send(field).to_s ]
        end
      end + [ shelter_url(facility) ]
    end
    send_data ListSpreadsheet.new(sheet_name: t("facilities.export.sheet_name"), title: t("facilities.list.heading"),
                                  subtitle: export_subtitle(@records, "facility"), headers: headers + [ t("facilities.export.link") ], rows: rows).render,
              filename: "facilities-#{Date.current.iso8601}.xlsx", type: Mime[:xlsx].to_s
  end

  # Printable resource book of the list as filtered: each open facility in full, up to 2,000 of the most recently
  # updated open facilities (closed and private records are left out).
  def send_resource_book(scope)
    scope = scope.reorder(Arel.sql("shelters.updated_at DESC NULLS LAST"), :id)
    # The printed guide is English only for now, so its title is too.
    pdf = I18n.with_locale(:en) do
      title = @campaign ? t("campaigns.show.resource_guide_title", name: @campaign.name) : t("facilities.resource_book.title")
      ResourceGuidePdf.new(scope, title: title, subtitle: @campaign&.status_label.to_s).render
    end
    name = @campaign ? "#{@campaign.slug}-resource-book" : "resource-book"
    send_data pdf, filename: "#{name}-#{Date.current.iso8601}.pdf", type: "application/pdf", disposition: "inline"
  end

  def addcondition(sql, *values)
    @cond[0] += " AND " unless @cond[0].empty?
    @cond[0] += sql
    @cond.concat(values)
  end

  private

  def require_sign_in_for_resource_book
    return if current_user
    store_location
    redirect_to(login_user_index_path, alert: t("facilities.flash.sign_in_to_download"))
  end


  def convert_search_to_params(search_data)
    return search_data[:query].to_h if search_data[:query].is_a?(Hash)
    converted_params = {}
    converted_params[:state] = search_data[:state] if search_data[:state].present?
    converted_params[:linesperpage] = search_data[:linesperpage] if search_data[:linesperpage].present?
    converted_params[:sort] = search_data[:fac_sort]&.join(",") if search_data[:fac_sort].present?
    converted_params[:hidden] = search_data[:hidden]&.join(",") if search_data[:hidden].present?
    converted_params
  end
end
