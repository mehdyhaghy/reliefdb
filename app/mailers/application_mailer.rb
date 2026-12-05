class ApplicationMailer < ActionMailer::Base
  default from: "from@example.com",
          # Marks our emails in Mailjet's reports (MailjetEvent): the account is shared with another site.
          "X-MJ-CustomID" => MailjetEvent::CUSTOM_ID
  layout "mailer"

  before_action :set_email_theme

  private

  # The email theme from Site settings; Admin › Site settings previews others with .with(email_theme: key).
  def set_email_theme
    @site = SiteSetting.current
    @theme = SiteTheme.find(params.to_h[:email_theme].presence || @site.email_theme)
  end
end
