class UserController < ApplicationController
  rate_limit to: 10, within: 3.minutes, only: [ :login, :forgot_password, :signup, :resend_verification ],
    with: -> { render plain: I18n.t("controllers.user.rate_limited"), status: :too_many_requests }

  def login
    @title = t("controllers.user.login_title")
    @user = User.new
    # Signing in from a page comes back to that page.
    session[:return_to] = safe_return_path(params[:return_to]) if params[:return_to].present?
    return unless request.post?

    if user = User.authenticate(params.dig(:user, :login), params.dig(:user, :password))
      return_to = session[:return_to]
      # The page asked for before signing in may be the previous person's (bug bash 261016-027):
      # if this account can't open it, go to the list instead of a "You can't open this page".
      return_to = nil if return_to.present? && !may_open?(user, return_to)
      set_current_user(user, remember: params[:remember_me] == "1")
      flash[:clear_tab_state] = true
      redirect_to return_to.presence || facilities_path_for_login, allow_other_host: false
    else
      flash.now[:message] = t("controllers.user.login_failed")
      render :login, status: :unprocessable_entity
    end
  end

  def default_url_options
    return super if ENV["PUBLIC_SITE_URL"].blank?

    origin = URI.parse(ENV.fetch("PUBLIC_SITE_URL"))
    super.merge(host: origin.host, protocol: origin.scheme, port: origin.port)
  end

  def signup
    @title = t("controllers.user.signup_title")
    @user = User.new
    return unless request.post?

    @user.assign_attributes(signup_params)
    if @user.save
      UserNotify.signup(@user, welcome_user_index_url(token: @user.generate_token_for(:email_verification))).deliver_now
      redirect_to login_user_index_path, notice: t("controllers.user.check_email")
    else
      render :signup, status: :unprocessable_entity
    end
  end

  def welcome
    @user = User.find_by_token_for(:email_verification, params[:token]) if params[:token].present?
    if @user && @user.deleted == 0
      @user.update!(verified: 1, priv_read: true, priv_new_shelters: true)
      set_current_user(@user)
    elsif !current_user
      redirect_to login_user_index_path, alert: t("controllers.user.verification_invalid")
    end
  end

  def resend_verification
    user = User.unverified?(params.dig(:user, :login))
    if user
      UserNotify.signup(user, welcome_user_index_url(token: user.generate_token_for(:email_verification))).deliver_now
    end
    redirect_to login_user_index_path, notice: t("controllers.user.verification_resent")
  end

  def forgot_password
    @title = t("controllers.user.reset_title")
    @user = User.new
    return unless request.post?

    user = User.find_by(email: params.dig(:user, :email).to_s.strip, deleted: 0)
    if user
      UserNotify.forgot_password(user, change_password_user_index_url(token: user.password_reset_token)).deliver_now
    end
    redirect_to login_user_index_path, notice: t("controllers.user.reset_sent")
  end

  def change_password
    @title = t("controllers.user.change_password_title")
    @user = if params[:token].present?
      User.find_by_password_reset_token(params[:token])
    else
      current_user
    end
    unless @user && @user.deleted == 0
      redirect_to login_user_index_path, alert: t("controllers.user.reset_invalid")
      return
    end
    return unless request.post?

    @user.change_password(params.dig(:user, :password).to_s, params.dig(:user, :password_confirmation).to_s)
    if @user.password.blank?
      @user.errors.add(:password, :blank)
      render :change_password, status: :unprocessable_entity
    elsif @user.save
      reset_user_session
      redirect_to login_user_index_path, notice: t("controllers.user.password_changed")
    else
      render :change_password, status: :unprocessable_entity
    end
  end

  def edit
    @title = t("controllers.user.preferences_title")
    @user = current_user
    if request.post? || request.patch?
      if @user.update(params.require(:user).permit(:firstname, :lastname, :country))
        @user.update_email_preferences(**EmailPreferencesController.form_choices(params))
        flash.now[:notice] = t("controllers.user.changes_saved")
      else
        render :edit, status: :unprocessable_entity
      end
    end
  end

  def delete
    user = current_user
    user.update!(deleted: 1, delete_after: 7.days.from_now)
    UserNotify.pending_delete(user, restore_deleted_user_index_url(token: user.generate_token_for(:account_restore))).deliver_now
    logout
  end

  def restore_deleted
    user = User.find_by_token_for(:account_restore, params[:token]) if params[:token].present?
    if user && user.deleted == 1 && user.delete_after&.future?
      user.update!(deleted: 0, delete_after: nil)
      redirect_to login_user_index_path, notice: t("controllers.user.account_restored")
    else
      redirect_to login_user_index_path, alert: t("controllers.user.restore_invalid")
    end
  end

  def logout
    return_to = safe_return_path(params[:return_to])
    reset_session
    @current_user = nil
    # The tab's list searches, filters and columns go too, so the next person starts clean (261016-027).
    flash[:clear_tab_state] = true
    # Stay on the same page, now as a visitor (pages that need an account go to sign-in).
    redirect_to return_to || login_user_index_path
  end

  private

  def protect?(action)
    !%w[login signup forgot_password change_password welcome resend_verification restore_deleted].include?(action)
  end

  def signup_params
    params.require(:user).permit(:login, :email, :password, :password_confirmation, :firstname, :lastname)
  end

  def facilities_path_for_login
    "/facilities/list"
  end
end
