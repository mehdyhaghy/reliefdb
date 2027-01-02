# Email preferences opened from the link in an email, without signing in: the signed token in the
# address names the user. The one-click unsubscribe (RFC 8058) is a POST from the mail program
# itself, so it skips the form check and needs no confirmation page.
class EmailPreferencesController < ApplicationController
  skip_forgery_protection only: :unsubscribe
  rate_limit to: 30, within: 1.minute, with: -> { head :too_many_requests }

  # The token in the address must not reach other sites through the Referer header.
  before_action { response.set_header("Referrer-Policy", "no-referrer") }
  before_action :find_user

  def show
    @title = t(".title")
  end

  def update
    @user.update_email_preferences(**EmailPreferencesController.form_choices(params))
    redirect_to email_preferences_path(token: params[:token]), notice: t(".saved")
  end

  # The mail program's Unsubscribe button. A kind turns off that type; none turns off all email.
  # Anything but a POST (a person opening the address) shows the preferences instead, since link
  # checkers and previews open links too, some with a HEAD request.
  def unsubscribe
    return redirect_to(email_preferences_path(token: params[:token])) unless request.post?
    kind = params[:kind].to_s
    if EmailPreference::KINDS.key?(kind)
      @user.update_email_preferences(kinds: { kind => false })
    else
      @user.update_email_preferences(all_off: true)
    end
    head :ok
  end

  # The account page and this page share one set of fields (email_preferences/_fields).
  def self.form_choices(params)
    email = params[:email]
    return {} unless email.respond_to?(:key?)
    kinds = EmailPreference::KINDS.keys.select { |kind| email.key?(kind) }.index_with { |kind| email[kind] }
    { kinds: kinds, all_off: email.key?(:all_off) ? email[:all_off] : nil }
  end

  private

  def protect?(_action) = false

  def find_user
    @user = User.find_by_token_for(:email_preferences, params[:token].to_s)
    @user = nil if @user && @user.deleted != 0
    return if @user
    return head(:not_found) if action_name == "unsubscribe" && request.post?
    @title = t("email_preferences.invalid.title")
    render "invalid", status: :not_found
  end
end
