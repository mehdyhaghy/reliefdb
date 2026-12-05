# Admin › Announcements: write an email to a group of users, try it on yourself, then send it.
# AnnouncementSenderJob does the sending, within the daily email limit in Admin › Settings.
module Admin
  class AnnouncementsController < ApplicationController
    TEST_PAUSE = 30.seconds

    before_action :find_announcement, except: %i[index new create audience_count who]
    WHO_LIMIT = 1000
    before_action :require_editable, only: %i[edit update deliver schedule unschedule destroy]
    # A second click on Send now, Schedule or Stop (double click, or two tabs) is answered with
    # the announcement's state instead of acting twice; the row lock in the model decides.
    rescue_from Announcement::NotEditable do
      redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_already_started")
    end

    def index
      @title = I18n.t("admin.announcements.index.title")
      @announcements = Announcement.newest_first.includes(:sent_by, :created_by).limit(100)
      @counts = AnnouncementRecipient.where(announcement_id: @announcements.map(&:id)).group(:announcement_id, :status).count
      @limit = SiteSetting.current.email_daily_limit
      @room = AnnouncementSenderJob.room_today
    end

    def new
      @title = I18n.t("admin.announcements.new.title")
      @announcement = Announcement.new
    end

    def create
      @announcement = Announcement.new(announcement_params.merge(created_by: current_user))
      if @announcement.save
        redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_saved")
      else
        @title = I18n.t("admin.announcements.new.title")
        render :new, status: :unprocessable_entity
      end
    end

    def show
      @title = @announcement.subject
      @audience_count = @announcement.audience_users.count if @announcement.editable?
      @counts = @announcement.counts
    end

    def edit
      @title = I18n.t("admin.announcements.edit.title")
    end

    def update
      if @announcement.update(announcement_params)
        redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_saved")
      else
        @title = I18n.t("admin.announcements.edit.title")
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @announcement.destroy!
      redirect_to admin_announcements_path, notice: I18n.t("admin.flash.announcement_deleted")
    end

    # The audience size as the form changes.
    def audience_count
      render json: { count: Announcement.audience_users(params[:audience] || {}).count }
    end

    # The people an audience reaches, to check before sending (Show who): from the form's current
    # choices, or a saved announcement's.
    def who
      audience = params[:id].present? ? Announcement.find(params[:id]).audience : (params[:audience] || {})
      @audience = Announcement.clean_audience(audience)
      users = Announcement.audience_users(@audience)
      @total = users.count
      @users = users.order(Arel.sql("LOWER(users.lastname), LOWER(users.firstname), users.login")).limit(WHO_LIMIT).includes(:shelters).to_a
      @title = I18n.t("admin.announcements.who.title")
    end

    # The email as it will look, addressed to the admin (Preview email).
    def preview
      mail = AnnouncementMailer.with(announcement: @announcement, user: current_user).announcement.message
      render html: mail.html_part.body.decoded.html_safe, layout: false # rubocop:disable Rails/OutputSafety -- built from sanitized HTML
    end

    # A copy to the admin's own address, marked [Test]; not counted as sent. A repeat within
    # TEST_PAUSE (a double click) sends nothing more.
    def send_test
      unless Rails.cache.write("announcement_test:#{@announcement.id}:#{current_user.id}", 1, expires_in: TEST_PAUSE, unless_exist: true)
        return redirect_to(admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_test_sent", email: current_user.email))
      end
      AnnouncementMailer.with(announcement: @announcement, user: current_user, test: true).announcement.deliver_now
      redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_test_sent", email: current_user.email)
    rescue StandardError => e
      Rails.logger.error("Announcement test failed: #{e.class}: #{e.message}")
      redirect_to admin_announcement_path(@announcement), alert: I18n.t("admin.flash.announcement_test_failed")
    end

    def deliver
      @announcement.start_sending!(by: current_user)
      redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_sending")
    end

    # Send later: the date and time come from the form in the site's time zone.
    def schedule
      at = Announcement.zone.parse(params[:scheduled_at].to_s) if params[:scheduled_at].present?
      @announcement.schedule!(at: at, by: current_user)
      redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_scheduled", time: I18n.l(@announcement.scheduled_at.in_time_zone(Announcement.zone), format: :long))
    rescue ActiveRecord::RecordInvalid, ArgumentError
      redirect_to admin_announcement_path(@announcement), alert: I18n.t("admin.flash.announcement_bad_time")
    end

    def unschedule
      @announcement.unschedule!
      redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_unscheduled")
    end

    def cancel
      @announcement.cancel!
      redirect_to admin_announcement_path(@announcement), notice: I18n.t("admin.flash.announcement_canceled")
    end

    private

    def find_announcement
      @announcement = Announcement.find(params[:id])
    end

    def require_editable
      redirect_to admin_announcement_path(@announcement), alert: I18n.t("admin.flash.announcement_locked") unless @announcement.editable?
    end

    def announcement_params
      params.require(:announcement).permit(:subject, :body_html, audience: [ :role, :signed_in_days, :campaign_id, { places: [] } ])
    end
  end
end
