# An admin announcement to one person, in the email theme, with an English footer and the
# one-click unsubscribe headers mail programs show as their own Unsubscribe button (RFC 8058).
class AnnouncementMailer < ApplicationMailer
  def announcement
    @announcement = params[:announcement]
    user = params[:user]
    token = user.generate_token_for(:email_preferences)
    @preferences_url = email_preferences_url(token: token, locale: nil)
    unsubscribe_url = email_unsubscribe_url(token: token, kind: "announcements", locale: nil)
    headers["List-Unsubscribe"] = "<#{unsubscribe_url}>"
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
    @body_html = styled_body(@announcement.body_html)
    @body_text = @announcement.body_text
    subject = params[:test] ? "[Test] #{@announcement.subject}" : @announcement.subject
    I18n.with_locale(:en) do
      # From the contact address (info@), not noreply: people can reply, and filters score it better.
      mail(to: user.email, from: email_address_with_name(UserSystem::CONFIG[:admin_email], @site.site_name), subject: subject,
           "X-MJ-CustomID" => "#{MailjetEvent::CUSTOM_ID}-announcement-#{@announcement.id}")
    end
  end

  private

  # Email programs ignore style sheets, so the theme's colors go on each element.
  def styled_body(html)
    doc = Nokogiri::HTML5.fragment(html.to_s)
    styles = {
      "a" => "color: #{@theme["color-primary"]};",
      "h2" => "margin: 20px 0 8px; font-family: #{@theme["font-heading"]}; font-size: 20px; line-height: 1.3;",
      "h3" => "margin: 16px 0 6px; font-family: #{@theme["font-heading"]}; font-size: 17px; line-height: 1.3;",
      "h4" => "margin: 14px 0 4px; font-size: 15px;",
      "p" => "margin: 0 0 12px;",
      "blockquote" => "margin: 0 0 12px; padding: 4px 12px; border-left: 3px solid #{@theme["color-line"]}; color: #{@theme["color-ink-muted"]};",
      "pre" => "margin: 0 0 12px; padding: 8px 12px; background: #{@theme["color-canvas"]}; white-space: pre-wrap;",
      "ul" => "margin: 0 0 12px; padding-left: 22px;", "ol" => "margin: 0 0 12px; padding-left: 22px;",
      "table" => "margin: 0 0 12px; border-collapse: collapse;",
      "th" => "padding: 4px 8px; border: 1px solid #{@theme["color-line"]}; text-align: left;",
      "td" => "padding: 4px 8px; border: 1px solid #{@theme["color-line"]};"
    }
    styles.each { |tag, style| doc.css(tag).each { |node| node["style"] = style } }
    doc.to_html.html_safe # rubocop:disable Rails/OutputSafety -- sanitized by Announcement when saved
  end
end
