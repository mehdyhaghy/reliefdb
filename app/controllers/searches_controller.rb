class SearchesController < ApplicationController
  include TableController

  # Saved searches belong to an account.
  before_action :require_account

  def new
    user = current_user
    @searches = user.searches.map { |s|
      [ s.save_name + I18n.l(s.updated_on, format: t("searches_controller.option_date_format")), s.id ]
      }
    @search_return = params[:from] if params[:from]
    @search_query = list_query(request.query_parameters).to_query
  end

  def post
     if params[:selected_action].nil?
       flash[:notice] = t("searches_controller.choose_action")
       redirect_to action: "new"
       return
     end
    if params[:selected_action] == "delete"
      if params[:update_id].nil?
        flash[:notice] = t("searches_controller.select_to_delete")
      else
        user_search = current_user.searches.find(params[:update_id])
        user_search.destroy!
      end
      redirect_to action: "new"
      return
    end
    user = current_user
    if params[:selected_action] == "new"
      if params[:newname].nil? || params[:newname].empty?
       flash[:notice] = t("searches_controller.name_required")
       redirect_to action: "new"
       return
      end
      if user.searches.count >= Search::MAX_PER_USER
        flash[:notice] = t("searches_controller.save_failed")
        redirect_to action: "new"
        return
      end
      srch = Search.new(user_id: current_user.id, save_name: params[:newname], save_data: build_search_data_from_params)
      user.searches << srch
      if srch.save
        redirect_to list_searches_path, notice: t("searches_controller.saved")
        return
      else
        flash[:notice] = t("searches_controller.save_failed")
        render action: "new"
      end
    end
    if params[:selected_action] == "update"
      if params[:update_id].nil?
       flash[:notice] = t("searches_controller.select_to_replace")
       redirect_to action: "new"
       return
      end
      search = user.searches.find(params[:update_id])
      search.save_data = build_search_data_from_params
      # A name typed while replacing renames the search.
      search.save_name = params[:newname].to_s.strip.first(30) if params[:newname].present?
      if search.save
        redirect_to list_searches_path, notice: t("searches_controller.saved")
        return
      else
        flash[:notice] = t("searches_controller.save_failed")
        render action: "new"
      end
    end
    if params[:selected_action] == "back"
      redirect_to controller: params[:from], action: "list"
    else
      redirect_to action: "list"
    end
  end

  def list
    user = current_user
    @searches = user.searches
  end

  private

  # List parameters a saved search keeps: the list's search, filters, sort and hidden columns.
  LIST_PARAMS = %w[q state county avail_need grid_filters item_ids sort hidden show_closed show_regional
                   show_only_my types_submitted types category item].freeze

  def list_query(source)
    source.to_h.slice(*LIST_PARAMS).select { |_, value| value.is_a?(String) || value.is_a?(Hash) }
  end

  def build_search_data_from_params
    from = %w[facilities conditions].include?(params[:from]) ? params[:from] : "facilities"
    ActiveSupport::HashWithIndifferentAccess.new(from: from, query: list_query(Rack::Utils.parse_nested_query(params[:query].to_s)))
  end

  def require_account
    return if current_user
    store_location
    flash[:notice] = t("searches_controller.log_in")
    redirect_to controller: "/user", action: "login"
  end
end
