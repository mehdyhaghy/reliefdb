# Organizations suggested and feedback sent from the Contact page. Admin only (not listed in the
# permission table).
module Admin
  class SuggestionsController < ApplicationController
    PER_PAGE = 50
    # The banner's minute check is not activity: it must not keep an idle session signed in, and once
    # signed out it gets an empty answer rather than a sign-in page that would be remembered.
    skip_before_action :login_required, only: :notice
    skip_after_action :update_session_activity, only: :notice
    before_action(only: :notice) { head :no_content unless current_user&.priv_admin }

    def index
      @title = I18n.t("admin.suggestions.index.title")
      @kind = params[:kind].presence_in(OrgSuggestion::KINDS) || "organization"
      @status = params[:status].presence_in(OrgSuggestion::STATUSES) || "new"
      scope = OrgSuggestion.where(kind: @kind, status: @status)
      @total = scope.count
      @counts = OrgSuggestion.where(kind: @kind).group(:status).count
      @new_by_kind = OrgSuggestion.pending.group(:kind).count
      @pages = [ (@total / PER_PAGE.to_f).ceil, 1 ].max
      @page = params[:page].to_i.clamp(1, @pages)
      @suggestions = scope.newest_first.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    end

    # The "suggestions waiting" banner alone, for the page's minute check (bug bash 261017-012).
    def notice
      render partial: "layouts/suggestions_banner_body"
    end

    # Hides the "suggestions waiting" banner until more arrive or the admin signs in again.
    def dismiss_notice
      session[:suggestions_seen] = params[:count].to_i
      redirect_back_or_to root_path
    end

    # Marks a suggestion done (handled) or new again.
    def update
      suggestion = OrgSuggestion.find(params[:id])
      suggestion.update!(status: params[:status].presence_in(OrgSuggestion::STATUSES) || "done")
      redirect_to admin_suggestions_path(kind: suggestion.kind, status: params[:return_status].presence_in(OrgSuggestion::STATUSES)),
                  notice: I18n.t("admin.flash.#{suggestion.feedback? ? "feedback" : "suggestion"}_#{suggestion.status}", name: suggestion.name)
    end

    def destroy
      suggestion = OrgSuggestion.find(params[:id])
      suggestion.destroy!
      redirect_to admin_suggestions_path(kind: suggestion.kind, status: params[:return_status].presence_in(OrgSuggestion::STATUSES)),
                  notice: I18n.t("admin.flash.#{suggestion.feedback? ? "feedback" : "suggestion"}_deleted", name: suggestion.name)
    end
  end
end
