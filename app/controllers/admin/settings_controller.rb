# Admin-only editing of site-wide settings: branding, contact and donation
# details, header quick links, the announcement banner and the website and email themes.
module Admin
  class SettingsController < ApplicationController
    FIELDS = %i[site_name site_tagline site_tagline_es site_tagline_fr site_tagline_pt site_title contact_general_name contact_general_email contact_general_phone
                contact_support_name contact_support_email about_contact_name about_contact_phone donate_payee donate_address donate_url donate_email
                quick_links banner_enabled banner_message banner_link_url banner_link_text banner_severity
                banner_starts_at banner_ends_at staff_ips mcp_enabled theme email_theme email_daily_limit].freeze

    def edit
      @title = I18n.t("admin.settings.edit.title")
      @setting = SiteSetting.instance
    end

    def update
      @setting = SiteSetting.instance
      if @setting.update(setting_params)
        MarkStaffVisitsJob.perform_later if @setting.saved_change_to_staff_ips?
        redirect_to edit_admin_settings_path, notice: I18n.t("admin.flash.settings_saved")
      else
        @title = I18n.t("admin.settings.edit.title")
        render :edit, status: :unprocessable_entity
      end
    end

    # A sample account email in the chosen email theme, for the Theme section's preview link.
    def email_preview
      theme = SiteTheme.keys.include?(params[:theme]) ? params[:theme] : SiteSetting.current.email_theme
      url = change_password_user_index_url(token: "example")
      mail = UserNotify.with(email_theme: theme).forgot_password(current_user, url).message
      render html: mail.html_part.body.decoded.html_safe, layout: false # rubocop:disable Rails/OutputSafety
    end

    private

    def setting_params
      params.require(:site_setting).permit(*FIELDS)
    end
  end
end
