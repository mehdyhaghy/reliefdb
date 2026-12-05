require "csv"

# Admin-only management of user privileges, account flags and facility memberships.
# Existing password data is never shown or editable here; passwords generated for
# new accounts are shown once in the response and never stored in plain text.
module Admin
  class UsersController < ApplicationController
    PER_PAGE = 50
    BATCH_MAX = 50
    # English labels; the interface shows admin.users.privilege_names.* and admin.users.filters.*.
    PRIVILEGES = {
      priv_read: "Read",
      priv_write: "Write",
      priv_new_shelters: "New facilities",
      priv_read_sensitive: "Sensitive contacts",
      priv_admin: "Admin"
    }.freeze
    # Testers can read, add facilities and edit only the facilities they added.
    BATCH_DEFAULT_PRIVILEGES = %i[priv_read priv_new_shelters].freeze
    FILTERS = { "verified" => "Verified", "unverified" => "Unverified", "deleted" => "Deleted" }.freeze

    # Sortable columns: SQL expression, blank test (nil when never blank) and first-click direction.
    FACILITY_COUNT_SQL = "(SELECT COUNT(*) FROM shelters_users WHERE shelters_users.user_id = users.id)".freeze
    REAL_EMAIL_SQL = "(CASE WHEN users.email ILIKE '%@#{User::PLACEHOLDER_EMAIL_DOMAIN}' THEN NULL ELSE users.email END)".freeze
    FULL_NAME_SQL = "CONCAT_WS(' ', users.firstname, users.lastname)".freeze
    SORTS = {
      "login" => { sql: ApplicationRecord.blank_last_sort("users.login"), blank: nil, dir: "asc" },
      "name" => { sql: ApplicationRecord.blank_last_sort(FULL_NAME_SQL), blank: "NULLIF(TRIM(#{FULL_NAME_SQL}), '') IS NULL", dir: "asc" },
      "email" => { sql: ApplicationRecord.blank_last_sort(REAL_EMAIL_SQL), blank: "NULLIF(TRIM(#{REAL_EMAIL_SQL}), '') IS NULL", dir: "asc" },
      "facilities" => { sql: FACILITY_COUNT_SQL, blank: nil, dir: "desc" },
      "last_login" => { sql: "users.logged_in_at", blank: "users.logged_in_at IS NULL", dir: "desc" },
      "created" => { sql: "users.created_at", blank: "users.created_at IS NULL", dir: "desc" }
    }.freeze
    # Every allowed ORDER BY, built once from the whitelist: blanks stay last both ways, login breaks ties.
    SORT_ORDERS = SORTS.each_with_object({}) do |(key, sort), orders|
      { "asc" => "ASC", "desc" => "DESC" }.each do |dir, sql_dir|
        order = [ sort[:blank], "#{sort[:sql]} #{sql_dir}", ("LOWER(users.login) ASC" unless key == "login") ].compact
        orders[[ key, dir ]] = order.map { |part| Arel.sql(part) }.freeze
      end
    end.freeze

    before_action :set_user, only: %i[edit update update_profile add_facility remove_facility send_password_reset]
    before_action :no_store, only: %i[create create_batch]

    def index
      @sort = SORTS.key?(params[:sort]) ? params[:sort] : "login"
      @dir = %w[asc desc].include?(params[:dir]) ? params[:dir] : SORTS[@sort][:dir]
      scope = filtered_users.order(*SORT_ORDERS.fetch([ @sort, @dir ]))
      @total = scope.count
      @pages = [ (@total / PER_PAGE.to_f).ceil, 1 ].max
      @page = params[:page].to_i.clamp(1, @pages)
      @users = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
      @facility_counts = User.joins(:shelters).where(id: @users.map(&:id)).group("users.id").count
      @deactivatable = deactivatable_users.count if search_term.present?
    end

    # The users list as filtered and sorted, as an Excel workbook (bug bash 261015-05): for
    # emailing users from a mailbox of your own. Placeholder addresses are left blank.
    def export
      sort = SORTS.key?(params[:sort]) ? params[:sort] : "login"
      dir = %w[asc desc].include?(params[:dir]) ? params[:dir] : SORTS[sort][:dir]
      users = filtered_users.order(*SORT_ORDERS.fetch([ sort, dir ])).limit(ListSpreadsheet::MAX_ROWS).to_a
      counts = User.joins(:shelters).where(id: users.map(&:id)).group("users.id").count
      headers = %w[login first_name last_name email verified deactivated privileges facilities last_login created].map { |key| t("admin.users.export.#{key}") }
      rows = users.map do |user|
        [ user.login, user.firstname, user.lastname, (user.email unless user.placeholder_email?), yes_no(user.verified.to_i == 1), yes_no(user.deleted.to_i == 1),
          PRIVILEGES.keys.select { |priv| user.public_send(priv) }.map { |priv| t("admin.users.privilege_names.#{priv}") }.join(", "),
          counts.fetch(user.id, 0).to_s, user.logged_in_at && l(user.logged_in_at.to_date, format: :grid), user.created_at && l(user.created_at.to_date, format: :grid) ]
      end
      xlsx = ListSpreadsheet.new(sheet_name: t("admin.users.export.sheet_name"), title: t("admin.users.export.title"),
                                 subtitle: t("admin.users.export.subtitle", count: users.size, date: l(Date.current, format: :grid)), headers:, rows:).render
      send_data xlsx, filename: "users-#{Date.current.iso8601}.xlsx", type: Mime[:xlsx].to_s
    end

    def new
      @user = User.new(priv_read: true)
    end

    def create
      @user = User.new(new_user_params.merge(verified: 1, deleted: 0))
      @user.email = @user.email.to_s.strip.presence
      placeholder = @user.email.nil?
      @user.email = User.placeholder_email(@user.login) if placeholder
      password = params.dig(:user, :password).to_s
      generated = password.blank?
      password = User.generate_password if generated
      @user.change_password(password)
      if @user.save
        if generated
          @created = [ { login: @user.login, name: full_name(@user), password: } ]
          render :created
        else
          redirect_to edit_admin_user_path(@user), notice: I18n.t("admin.flash.user_created", login: @user.login)
        end
      else
        @user.email = nil if placeholder
        render :new, status: :unprocessable_entity
      end
    end

    def new_batch
      @batch = { prefix: "tester", count: 10, name: "", privileges: BATCH_DEFAULT_PRIVILEGES }
    end

    def create_batch
      prefix = params[:prefix].to_s.strip.downcase
      count = params[:count].to_i
      name = params[:name].to_s.strip.first(80)
      privileges = PRIVILEGES.keys.select { |field| params.dig(:privileges, field) == "1" }
      @batch = { prefix:, count:, name:, privileges: }
      unless prefix.match?(/\A[a-z0-9_]{1,36}\z/) && count.between?(1, BATCH_MAX)
        @batch_error = I18n.t("admin.users.new_batch.invalid", max: BATCH_MAX)
        render :new_batch, status: :unprocessable_entity
        return
      end

      @created = build_batch(prefix, count, name, privileges)
      @csv = CSV.generate do |csv|
        csv << %w[login name password]
        @created.each { |row| csv << [ row[:login], csv_safe(row[:name]), row[:password] ] }
      end
      @csv_name = "#{prefix}-accounts.csv"
      render :created
    end

    # Deactivates the accounts matching the current search, sparing admins and yourself.
    def deactivate_matching
      if search_term.blank?
        redirect_to admin_users_path
        return
      end
      users = deactivatable_users.to_a
      count = User.where(id: users.map(&:id)).update_all(deleted: 1, updated_at: Time.current)
      users.each { |user| log_user_change(user, "deleted" => [ user.deleted, 1 ]) }
      redirect_to admin_users_path(q: params[:q], status: params[:status].presence, sort: params[:sort].presence, dir: params[:dir].presence),
                  notice: I18n.t("admin.flash.users_deactivated", count:)
    end

    def edit
      @facilities = @user.shelters.to_a
      term = params[:facility_query].to_s.strip.first(100)
      return if term.blank?
      candidates = term.match?(/\A\d+\z/) ? Shelter.where(id: term.to_i) : Shelter.where("shelters.name ILIKE ?", "%#{Shelter.sanitize_sql_like(term)}%")
      @candidates = candidates.where.not(id: @facilities.map(&:id)).order(:name).limit(20).to_a
    end

    def update
      attributes = user_params.to_h
      if @user == current_user && (attributes["priv_admin"] == "0" || attributes["deleted"] == "1")
        redirect_to edit_admin_user_path(@user), alert: I18n.t("admin.flash.user_self_lockout")
        return
      end
      @user.assign_attributes(attributes)
      changes = @user.changes.slice(*PRIVILEGES.keys.map(&:to_s), "verified", "deleted")
      @user.save!(validate: false)
      log_user_change(@user, changes)
      redirect_to edit_admin_user_path(@user), notice: I18n.t("admin.flash.user_saved", login: @user.login)
    end

    # Name and email, for typos and changed addresses. Each change is recorded in the user's change
    # history with who made it; a blank email keeps (or gives) a placeholder address.
    def update_profile
      attributes = params.require(:user).permit(:firstname, :lastname, :email).to_h.transform_values { |value| value.to_s.strip }
      attributes["email"] = attributes["email"].presence || (@user.placeholder_email? ? @user.email : User.placeholder_email(@user.login))
      @user.assign_attributes(attributes)
      errors = profile_errors
      if errors.any?
        redirect_to edit_admin_user_path(@user), alert: errors.to_sentence
        return
      end
      changes = @user.changes.slice("firstname", "lastname", "email")
      @user.save!(validate: false)
      log_user_change(@user, changes)
      redirect_to edit_admin_user_path(@user), notice: I18n.t("admin.flash.user_saved", login: @user.login)
    end

    # Admins never set passwords; they email the user a link to set one themselves.
    def send_password_reset
      if @user.email.blank? || @user.placeholder_email? || @user.deleted.to_i == 1
        redirect_to edit_admin_user_path(@user), alert: I18n.t("admin.flash.user_reset_no_email", login: @user.login)
      else
        UserNotify.forgot_password(@user, change_password_user_index_url(token: @user.password_reset_token)).deliver_now
        redirect_to edit_admin_user_path(@user), notice: I18n.t("admin.flash.user_reset_sent", login: @user.login, email: @user.email)
      end
    end

    def add_facility
      shelter = Shelter.find_by(id: params[:shelter_id])
      if shelter.nil?
        redirect_to edit_admin_user_path(@user), alert: I18n.t("admin.flash.user_facility_not_found")
      elsif @user.shelters.exists?(shelter.id)
        redirect_to edit_admin_user_path(@user), notice: I18n.t("admin.flash.user_facility_exists", login: @user.login, name: shelter.name)
      else
        @user.shelters << shelter
        redirect_to edit_admin_user_path(@user), notice: I18n.t("admin.flash.user_facility_added", login: @user.login, name: shelter.name)
      end
    end

    def remove_facility
      shelter = @user.shelters.find_by(id: params[:shelter_id])
      @user.shelters.delete(shelter) if shelter
      redirect_to edit_admin_user_path(@user), notice: shelter ? I18n.t("admin.flash.user_facility_removed", login: @user.login, name: shelter.name) : I18n.t("admin.flash.user_facility_unassigned")
    end

    private

    def set_user
      @user = User.find(params[:id])
    end

    def no_store
      response.headers["Cache-Control"] = "no-store"
    end

    def search_term
      params[:q].to_s.strip.first(100)
    end

    def filtered_users
      scope = User.all
      if (term = search_term).present?
        like = "%#{User.sanitize_sql_like(term)}%"
        scope = scope.where("users.login ILIKE :like OR users.firstname ILIKE :like OR users.lastname ILIKE :like OR users.email ILIKE :like", like:)
      end
      case params[:status]
      when "verified" then scope.where(verified: 1, deleted: 0)
      when "unverified" then scope.where(verified: [ 0, nil ], deleted: 0)
      when "deleted" then scope.where(deleted: 1)
      else scope
      end
    end

    def deactivatable_users
      filtered_users.where(deleted: [ 0, nil ]).where(priv_admin: [ false, nil ]).where.not(id: current_user.id)
    end

    def build_batch(prefix, count, name, privileges)
      taken = User.where("users.login LIKE ?", "#{User.sanitize_sql_like(prefix)}%").pluck(:login).to_set(&:downcase)
      taken.merge(User.where("users.email ILIKE ?", "#{User.sanitize_sql_like(prefix)}%@#{User::PLACEHOLDER_EMAIL_DOMAIN}").pluck(:email).map { |email| email.downcase.delete_suffix("@#{User::PLACEHOLDER_EMAIL_DOMAIN}") })
      flags = PRIVILEGES.keys.index_with { |field| privileges.include?(field) }
      created = []
      number = 0
      User.transaction do
        while created.size < count
          number += 1
          login = format("%s%02d", prefix, number)
          next if taken.include?(login)
          password = User.generate_password
          user = User.new(login:, firstname: name.presence || prefix.capitalize, lastname: format("%02d", number),
                          email: User.placeholder_email(login), verified: 1, deleted: 0, **flags)
          user.change_password(password)
          user.save!
          created << { login:, name: full_name(user), password: }
        end
      end
      created
    end

    def yes_no(value) = t(value ? "admin.users.export.yes" : "admin.users.export.no")

    def full_name(user)
      [ user.firstname, user.lastname ].compact_blank.join(" ")
    end

    # Keeps spreadsheet apps from treating a name as a formula.
    def csv_safe(value)
      value.to_s.start_with?("=", "+", "-", "@") ? "'#{value}" : value
    end

    def profile_errors
      scope = "admin.users.edit.profile_errors"
      errors = []
      errors << I18n.t("name", scope:) if @user.firstname.blank? || @user.lastname.blank? || [ @user.firstname, @user.lastname ].any? { |name| name.length > 80 }
      if !@user.placeholder_email? && (@user.email.length > 255 || !@user.email.match?(URI::MailTo::EMAIL_REGEXP))
        errors << I18n.t("email_invalid", scope:)
      elsif User.where.not(id: @user.id).where("LOWER(users.email) = ?", @user.email.downcase).exists?
        errors << I18n.t("email_taken", scope:)
      end
      errors
    end

    LOGGED_LABELS = { "firstname" => "First name", "lastname" => "Last name", "email" => "Email", "verified" => "Email verified",
                      "deleted" => "Deactivated" }.merge(PRIVILEGES.transform_keys(&:to_s)).freeze

    # Name, email, privilege and account changes go in the user's change history with the admin who
    # made them, and in the log. Recorded in English like the other change histories.
    def log_user_change(user, changes)
      changes = changes.reject { |field, (before, after)| logged_value(field, before) == logged_value(field, after) }
      return if changes.empty?
      lines = changes.map { |field, (before, after)| "<b>#{LOGGED_LABELS.fetch(field)}:</b> #{ERB::Util.html_escape(logged_value(field, before))} → #{ERB::Util.html_escape(logged_value(field, after))}" }
      History.create!(objtype: "User", objid: user.id, updated_by_id: current_user.id, timestamp: Time.current, was_new: false,
                      update_desc: ([ "<b>Changed by an admin</b>" ] + lines).join("<br>"))
      Rails.logger.info("Admin #{current_user.login} changed #{changes.keys.join(", ")} of user #{user.login} (#{user.id})")
    end

    # Flags as Yes/No (stored as true/false or 1/0); placeholder addresses as "(no email)".
    def logged_value(field, value)
      return ActiveModel::Type::Boolean.new.cast(value.to_s) ? "Yes" : "No" unless field.in?(%w[firstname lastname email])
      return "(no email)" if field == "email" && value.to_s.downcase.end_with?("@#{User::PLACEHOLDER_EMAIL_DOMAIN}")
      value.to_s.presence || "(blank)"
    end

    def user_params
      params.require(:user).permit(*PRIVILEGES.keys, :verified, :deleted)
    end

    def new_user_params
      params.require(:user).permit(:login, :firstname, :lastname, :email, *PRIVILEGES.keys)
    end
  end
end
