class ConditionsController < ApplicationController
  before_action :normalize_filter_selections
  include TableController
  helper :shelters

  # cache_sweeper is deprecated in modern Rails
  # Cache invalidation should be handled in model callbacks or service objects

  def index
    # Redirect to list with any URL parameters preserved
    redirect_to action: "list", params: request.query_parameters
  end

  def self.default_hidecols
    [ 2, 3, 12 ]
  end
  def self.tableid
    "condition_list"
  end
  def self.hidecolname
    "conditions_hidecols"
  end
  def self.cols
    Condition::COLS
  end
  def self.sortclass
    Condition
  end

  def default_sort_name
    "Update"
  end
  #-----old code above this line/new code below this line-----------------------------------------------------
  def filter
    redirect_to action: "list", params: request.query_parameters.except("filters")
  end

  def listall
    # Clear item/category filters based on list type
    # These will now be handled via URL parameters
    session[:list_type] = "conditions"
    list
  end

  def list
    # The item search box filters the Item column (contains), keeping the other filters.
    if params.key?(:item_search)
      filters = JSON.parse(params[:grid_filters].presence || "{}") rescue {}
      filters = {} unless filters.is_a?(Hash)
      term = params[:item_search].to_s.strip.first(100)
      if term.present?
        filters["items.name as item_name"] = { filterType: "text", type: "contains", filter: term }
      else
        filters.delete("items.name as item_name")
      end
      query = request.query_parameters.except("item_search", "page", "grid_filters")
      query[:grid_filters] = filters.to_json if filters.any?
      redirect_to action: "list", params: query
      return
    end
    # Old category/item links open this same grid with an ordinary column filter.
    if params[:category].present? && params[:category] != "All" || params[:item].present? && params[:item] != "All"
      filters = JSON.parse(params[:grid_filters].presence || "{}") rescue {}
      filters = {} unless filters.is_a?(Hash)
      if (item = Item.find_by(id: params[:item]))
        filters["items.name as item_name"] = { filterType: "text", type: "equals", filter: item.name }
      elsif (category = Category.find_by(id: params[:category]))
        filters["categories.name"] = { filterType: "text", type: "equals", filter: category.name }
      end
      redirect_to action: "list", params: request.query_parameters.except("category", "item", "page").merge(grid_filters: filters.to_json)
      return
    end
    @state = params[:state] || "All"
    if params[:preset]
      begin
        srch = Search.find(params[:preset])
        # Convert saved search data to URL parameters and redirect
        redirect_to action: "list", params: convert_search_to_params(srch.save_data)
        return
      rescue
        flash[:notice] = t("conditions_controller.search_missing")
        redirect_to action: "filter"
        return
      end
    end

    # Clear all filters - redirect to clean URL
    if params[:clear] == "true"
      redirect_to action: "list"
      return
    end

    # Initialize for database queries
    @filter = ""
    @cond = [ "" ]

    # Set up searches dropdown for logged in users
    @searches = Search.where(user_id: current_user.id).pluck(:save_name, :id) if current_user

    # Use URL parameters for column visibility
    @cond_hidden = (params[:hidden] || "").split(",").reject(&:blank?)
    # The first view: place, who, what is needed or available and when it was last updated; then
    # their website and phone (people come to this list for needs, not links: bug bash 261204-001,
    # 261209-001). The other columns follow to the right.
    leading = [ "shelters.country", "shelters.state", "shelters.town", "shelters.name as shelter_name", "items.name as item_name",
                "conditions.qty_needed", "conditions.surplus_individual", "conditions.updated_at", "shelters.website", "shelters.main_phone" ]
    @cond_columns = (leading + (Condition.cols - leading)) - @cond_hidden

    # Handle availability/need filtering from URL parameters
    avail_need = params[:avail_need]
    if avail_need.present?
      @cond_columns << "conditions.qty_needed" if !@cond_columns.include?("conditions.qty_needed") && !@cond_hidden.include?("conditions.qty_needed")
      @cond_columns << "conditions.surplus_individual" if !@cond_columns.include?("conditions.surplus_individual") && !@cond_hidden.include?("conditions.surplus_individual")

      if avail_need == "Surplus" || avail_need == "Both"
        if avail_need != "Both"
          @filter += (@filter.length > 0 ? ", " : "") + " Available "
        end
        cond_1 = "(conditions.type = 'Surplus')"
      end

      if avail_need == "Need" || avail_need == "Both"
        if avail_need != "Both"
          @filter += (@filter.length > 0 ? ", " : "") + " Needs "
        end

        submitted_levels = params[:urgency_levels]
        if submitted_levels.blank? && params[:urgency_submitted] != "1"
          cond_2 = "(conditions.type = 'Need')"
        else
          selected_levels = (submitted_levels || {}).select { |key, value| value.to_s == "1" && Need::Urgency.levels.key?(key.to_i) && key.to_s == key.to_i.to_s }.keys.map(&:to_i)
          cond_2 = selected_levels.empty? ? "(1 = 0)" : "(conditions.type = 'Need' AND conditions.urgency IN (#{selected_levels.join(',')}))"
        end

      end

      if avail_need == "Both"
        addcondition("(" + cond_1 + " OR " + cond_2 + ")")
      else
        addcondition(cond_1) if cond_1
        addcondition(cond_2) if cond_2
      end
    end

    # Category and item filtering from URL parameters
    @list_type = "conditions"
    if params[:category].present? && params[:category] != "All" && (params[:item].blank? || params[:item] == "All")
      @selected_category = Category.find_by(id: params[:category])
      if @selected_category
        addcondition("categories_items.category_id = ?", params[:category])
        @filter += " Category='#{@selected_category.name}'"
        @list_type = "category"
      end
    end

    if params[:item].present? && params[:item] != "All"
      @selected_item = Item.find_by(id: params[:item])
      if @selected_item
        addcondition("conditions.item_id = ?", params[:item])
        @filter += " Item='#{@selected_item.name}'"
        @list_type = "item"
      end
    end

    if params[:state].present? && params[:state] != "All"
      @state = params[:state]
      addcondition("shelters.state = ?", @state)
    end
    addcondition("shelters.parish = ?", params[:county]) if params[:county].present? && params[:county] != "All"
    addcondition("COALESCE(shelters.status, 0) != ?", Shelter::CLOSED) unless show_closed?
    addcondition("COALESCE(shelters.facility_type, 0) != ?", 5) if params[:show_regional] == "0"
    if params[:types_submitted] == "1"
      chosen = (params[:types] || {}).select { |_, value| value == "1" }.keys
      type_ids = Shelter::FacilityType.levels.select { |_, name| chosen.include?(name) }.keys
      addcondition("shelters.facility_type IN (?)", type_ids) unless type_ids.sort == Shelter::FacilityType.levels.keys.sort
    end
    if params[:show_only_my] == "1" && current_user
      addcondition("(shelters_users.shelter_id = shelters.id) AND (shelters_users.user_id = ?)", current_user.id)
    end

    params[:page] = [ params[:page].to_i, 1 ].max
    # Use URL parameters for pagination instead of session
    @linesperpage = params[:linesperpage]&.to_i || 20
    @linesperpage = 500 if params[:linesperpage] == "All" || @linesperpage > 500
    @linesperpage = @linesperpage.clamp(1, 500)
    @offset = (params[:page].to_i - 1) * @linesperpage

    GridFilters.clauses(params[:grid_filters], Condition.cols).each { |clause| addcondition(*clause) }
    # A place or facility search (city, state, country or name), the same as the Facilities
    # list's search box, which carries over between the two lists in a tab.
    if (place = Shelter.town_and_state_sql(params[:q].to_s.strip.first(100)))
      addcondition(place) # "Ayer, MA"
    elsif (term = params[:q].to_s.strip.first(100)).present?
      term, corrected = SearchCorrection.resolve(term) if close_spellings?
      @corrected_search = term if corrected
      addcondition(*FacilityTextSearch.condition(term))
    end
    # Entries for internal-use-only items are for coordinators only.
    addcondition("conditions.item_id NOT IN (#{Item::INTERNAL_ONLY_IDS_SQL})") unless Category.show_internal?(current_user)
    grid_model = JSON.parse(params[:grid_filters].presence || "{}") rescue {}
    @category_items = []
    @item_filter = nil
    @condition_grid_title = t("conditions_controller.grid_title")
    coordinator = Item.coordinator?(current_user)
    # Items chosen in the item filter (ids); "… * (ANY/ALL Types)" includes its sub-items.
    @selected_item_ids = ConditionItemFilter.parse_ids(params[:item_ids])
    addcondition("conditions.item_id IN (?)", Item.expand_any_all(@selected_item_ids)) if @selected_item_ids.any?
    if grid_model.is_a?(Hash) && grid_model["categories.name"].is_a?(Hash)
      # Coordination metadata (affiliations, clusters, command units) is for coordinators.
      addcondition("conditions.item_id NOT IN (#{Item::COORDINATION_IDS_SQL})") unless coordinator
      category_term = grid_model["categories.name"]["filter"].to_s
      # Stored category names -> short title labels (the label text is translated; matching stays on the stored name).
      labels = { "Meals" => :meals, "Social Services" => :services, "Housing" => :housing, "Medical" => :medical, "Shelter Supplies" => :shelter_supplies, "Clothing" => :clothing, "Volunteer" => :volunteers }
      category_label = labels.key?(category_term) ? t("conditions_controller.category_labels.#{labels[category_term]}") : category_term.sub(/\ACategory[^:]*:\s*/i, "")
      @condition_grid_title = t("conditions_controller.grid_title_with_category", title: @condition_grid_title, category: category_label) if category_label.present?
      category_clause = GridFilters.clause("grid_category.name", grid_model["categories.name"])
      if category_clause
        category_ids = Category.from("categories grid_category").where(category_clause).pluck("grid_category.id")
        category_ids &= Category.visible_to(current_user).ids
        items = Item.visible_to(current_user).joins(:categories).where(categories: { id: category_ids })
        items = items.without_coordination unless coordinator
        @category_items = items.distinct.order(:name).to_a
        @item_filter = ConditionItemFilter.new(items: @category_items, selected_ids: @selected_item_ids,
                                               condition_type: (params[:avail_need] if %w[Surplus Need].include?(params[:avail_need])),
                                               include_closed: show_closed?)
      end
    end

    # Build secure query using ActiveRecord
    query = build_secure_conditions_query(@cond)
    @records = query.count
    @pages = @records.divmod(@linesperpage)[0] + (@records.divmod(@linesperpage)[1] > 0 ? 1:0)
    params[:page] = [ params[:page].to_i, [ @pages, 1 ].max ].min
    @offset = (params[:page].to_i - 1) * @linesperpage

    # Build secure paginated query with URL-based sorting
    @current_sort = params[:sort].present? ? params[:sort].split(",") : []
    order_clause = build_secure_order_clause(@current_sort)
    return send_list_export(build_secure_conditions_query(@cond).order(order_clause)) if request.format.xlsx?
    @conditions = build_secure_conditions_query(@cond)
                    .order(order_clause)
                    .limit(@linesperpage)
                    .offset(@offset)
    render action: "newlist"
  end

  def addcondition(newcond, *newparams)
    @cond = [ "" ] if @cond.nil?
    @cond[0] += (@cond[0].length > 0 ? " AND ":"") + newcond
    @cond.concat(newparams)
  end
  #-----new code above this line/old code below this line-----------------------------------------------------

  def show
    begin
      @condition = Condition.joins(:shelter, :item).find(params[:id])
    rescue
      flash[:notice] = t("conditions_controller.invalid_id")
      redirect_to action: "list"
      return
    end
    @title = t(@condition.is_a?(Need) ? "conditions_controller.show_title.need" : "conditions_controller.show_title.surplus", name: @condition.name)
    store_location
  end

  def new
    unless %w[Need Surplus].include?(params[:type])
      head :bad_request
      return
    end
    @condition = params[:type] == "Need" ? Need.new : Surplus.new
    @title = t(params[:type] == "Need" ? "conditions_controller.new_title.need" : "conditions_controller.new_title.surplus")
    @condition.urgency = 3
    @condition.crate_preference = 0
    @condition.can_buy_local = 0
    @condition.shelter = Shelter.find(params[:shelter])
  end

  def create
    if params[:items]
      items = params[:items].keys.map { |i| Item.visible_to(current_user).find_by(id: i.to_i) }
    else
      items = []
    end
    if params[:new_items]
      cat = Category.find_by_name("New/Unassigned")
      params[:new_items].split(/\n|\r/).each { |itemname|
        itemname.strip!
        if itemname and itemname.size > 2
          if not item = Item.where("upper(name) = ?", itemname.upcase).first
            item = Item.new
            item.name = itemname
            item.categories = [ cat ]
            item.set_updated_by current_user
            item.save
          end
        items << item
        end
        }
    end
    if params[:condition][:item_id]
      items << Item.visible_to(current_user).find_by(id: params[:condition][:item_id].to_i)
    end
    success = true
    partial = false
    @shelter = Shelter.find_by_id(params[:shelter].to_i)
    for item in items
      if params[:type] == "Need"
        @condition = Need.new
        @condition.assign_attributes(condition_params)
      elsif params[:type] == "Surplus"
        @condition = Surplus.new
        @condition.assign_attributes(condition_params)
      else
        # Error condition; how to handle? XXX
      end
      @condition.shelter = @shelter
      @condition.item = item
      @condition.set_updated_by current_user
      if @condition.save
        partial = true
      else
        success = false
      end
    end
    @shelter.update_cond(current_user)
    if success
      flash[:notice] = t("conditions_controller.created")
      redirect_to shelter_path(@shelter)
    elsif partial
      flash[:notice] = t("conditions_controller.partly_created")
      redirect_to shelter_path(@shelter)
    else
      render action: "new"
    end
  end

  def edit
    @condition = Condition.joins(:shelter, :item).find(params[:id])
    @title = t(@condition.class == Need ? "conditions_controller.edit_title.need" : "conditions_controller.edit_title.surplus", name: @condition.name)
  end

  def update
    @condition = Condition.joins(:shelter, :item).find(params[:id])
    @condition.set_updated_by current_user

    if @condition.update(condition_params)
      @condition.shelter.update_cond(current_user)
      flash[:notice] = t("conditions_controller.updated")
      if params[:return_to_shelter] == "1"
        redirect_to shelter_path(@condition.shelter_id)
      else
        redirect_back_or_default controller: "shelters", action: "show", id: @condition.shelter_id
      end
    else
      render action: "edit"
    end
  end

  def destroy
    condition = Condition.joins(:shelter, :item).find(params[:id])
    shelter = condition.shelter_id
    condition.destroy
    redirect_to controller: "shelters", action: "show", id: shelter
  end

  def matches
    @avail = (params[:avail] == "1")
    @shelter = Shelter.find(params[:id])
    # Facilities on the map start with nearby matches; "any distance" (radius=all) shows them all.
    @radius =
      if @shelter.latitude.blank? || params[:radius] == "all" then nil
      elsif Shelter::MATCH_RADII.include?(params[:radius].to_i) then params[:radius].to_i
      else Shelter::DEFAULT_MATCH_RADIUS
      end
    @matches = @shelter.matches(@avail, within_miles: @radius, include_closed: show_closed?).to_a
    @title = t(@avail ? "conditions_controller.matches_title.surplus" : "conditions_controller.matches_title.need", name: @shelter.name)
    store_location
  end

  private

  def condition_params
    # Get parameters based on the condition type (Need or Surplus)
    param_key = @condition.class.name.downcase.to_sym
    raw_params = params[param_key] || params[:condition] || {}

    # Common permitted parameters for all condition types
    permitted = [ :item_id, :packaged_as, :info_source, :notes ]

    # Add type-specific parameters
    if @condition.is_a?(Need)
      permitted += [ :qty_needed, :urgency, :can_buy_local ]
    elsif @condition.is_a?(Surplus)
      permitted += [ :surplus_individual ]
    end

    # Permit the parameters
    raw_params.permit(permitted)
  end

  def convert_search_to_params(search_data)
    return search_data[:query].to_h if search_data[:query].is_a?(Hash)
    converted_params = {}
    converted_params[:category] = search_data[:category] if search_data[:category].present?
    converted_params[:item] = search_data[:item] if search_data[:item].present?
    converted_params[:state] = search_data[:state] if search_data[:state].present?
    converted_params[:avail_need] = search_data[:avail_need] if search_data[:avail_need].present?
    converted_params[:urgency_levels] = search_data[:urgency_levels] if search_data[:urgency_levels].present?
    converted_params[:linesperpage] = search_data[:linesperpage] if search_data[:linesperpage].present?
    converted_params[:sort] = search_data[:cond_sort]&.join(",") if search_data[:cond_sort].present?
    converted_params[:hidden] = search_data[:cond_hidden]&.join(",") if search_data[:cond_hidden].present?
    converted_params
  end

  # Excel download of the availability/needs list as filtered and sorted on screen
  # (signed-in users only); contact fields follow the same privacy as the grid.
  def send_list_export(scope)
    return redirect_to(login_user_index_path, alert: t("conditions_controller.export.sign_in")) unless current_user
    headers = @cond_columns.flat_map do |column|
      name = Condition.col_names[Condition.cols.index(column)]
      column == "conditions.updated_at" ? [ name, t("conditions_controller.export.updated_by") ] : [ name ]
    end
    rows = scope.limit(ListSpreadsheet::MAX_ROWS).map do |condition|
      @cond_columns.flat_map do |column|
        case column.split.first
        when "shelters.name" then [ condition.shelter_name ]
        when "items.name" then [ condition.item_name ]
        when "categories.name" then [ condition.item.visible_categories(current_user).map(&:name).sort.join(", ") ]
        when "shelters.main_phone" then [ condition.shelter.access("main_phone", current_user).presence || t("conditions_controller.export.not_provided") ]
        when "shelters.website" then [ condition.shelter.website.to_s ]
        when "shelters.status" then [ condition.status.to_s ]
        when "conditions.qty_needed" then [ condition.need_qty ]
        when "conditions.surplus_individual" then [ condition.avail_qty ]
        when "conditions.updated_at" then [ condition.updated_at, helpers.editor_name(condition.updated_by_user) ]
        else [ condition.send(column.split(".").last).to_s ]
        end
      end + [ shelter_url(condition.shelter_id) ]
    end
    send_data ListSpreadsheet.new(sheet_name: t("conditions_controller.export.sheet_name"), title: @condition_grid_title.presence || t("conditions_controller.grid_title"),
                                  subtitle: export_subtitle(@records, "entry"), headers: headers + [ t("conditions_controller.export.link") ], rows: rows).render,
              filename: "#{(@condition_grid_title.presence || "availability-needs").parameterize}-#{Date.current.iso8601}.xlsx", type: Mime[:xlsx].to_s
  end

  def build_secure_conditions_query(conditions_array)
    query = Condition.joins(:shelter, :item)
                    .joins("LEFT OUTER JOIN users uc ON uc.id = conditions.updated_by_id")
                    .preload(:shelter, :updated_by_user, item: :categories)

    if conditions_array[0].include?("shelters_users")
      query = query.joins("JOIN shelters_users ON shelters_users.shelter_id = shelters.id")
    end

    if conditions_array[0].include?("categories_items.category_id")
      query = query.joins("JOIN categories_items ON categories_items.item_id = conditions.item_id")
    end

    # Apply WHERE conditions using parameterized queries
    where_clause = conditions_array[0].gsub(/\(shelters_users.shelter_id = shelters.id\) AND/, "")
    conditions_params = conditions_array[1..-1]

    if where_clause.present?
      query = query.where(where_clause, *conditions_params)
    end

    query
  end

  def build_secure_order_clause(sort_params)
    return "conditions.updated_at DESC" if sort_params.blank?

    sort_params.collect do |c|
      column_index = Condition.cols.index(c.gsub(/\ DESC|\ ASC/, ""))
      next unless column_index

      sort_column = Condition.col_for_sort[column_index]
      direction = c[c.rindex(" ") + 1, c.length]
      "#{sort_column} #{direction}"
    end.compact.join(",") || "conditions.updated_at DESC"
  end
end
