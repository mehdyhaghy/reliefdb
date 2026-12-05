class UserNotify < ApplicationMailer
  # Account emails are written in the language the person was using on the site.
  def signup(user, url)
    account_email(user, :signup, url)
  end

  def forgot_password(user, url)
    account_email(user, :forgot_password, url)
  end

  def pending_delete(user, url)
    account_email(user, :pending_delete, url)
  end

  private

  # A plain-text part, and an HTML part in the email theme with the link as a button.
  def account_email(user, kind, url)
    subject = I18n.t("user_notify.subject", subject: I18n.t("user_notify.#{kind}.subject"))
    body = I18n.t("user_notify.body", name: user.firstname.to_s, message: I18n.t("user_notify.#{kind}.message"), url: url, login: user.login.to_s)
    @user = user
    @kind = kind
    @url = url
    mail(to: user.email, from: UserSystem::CONFIG[:email_from], subject: subject) do |format|
      format.text { render plain: body }
      format.html { render "user_notify/account_email" }
    end
  end
end
