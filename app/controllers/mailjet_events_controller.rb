# Mailjet's event callback (unsubscribes, spam reports, hard bounces; see MailjetEvent). It has to
# be reachable from the internet, so the address carries a long secret (MAILJET_EVENTS_SECRET);
# a wrong or missing secret gets 404. Register it with bin/rails mailjet:register_events.
class MailjetEventsController < ApplicationController
  skip_before_action :login_required
  skip_forgery_protection
  rate_limit to: 120, within: 1.minute, with: -> { head :too_many_requests }

  MAX_BYTES = 1.megabyte

  def create
    secret = ENV["MAILJET_EVENTS_SECRET"].to_s
    return head(:not_found) if secret.length < 32 || !ActiveSupport::SecurityUtils.secure_compare(params[:secret].to_s, secret)
    return head(:content_too_large) if request.content_length.to_i > MAX_BYTES

    events = JSON.parse(request.raw_post.presence || "[]")
    Array.wrap(events).first(1000).each { |event| MailjetEvent.apply(event) }
    head :ok
  rescue JSON::ParserError
    head :bad_request
  end
end
