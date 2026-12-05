# Mailjet's reports about our emails (POST /mailjet/events/:secret). Mail programs show Mailjet's
# own Unsubscribe button on every email, so an unsubscribe there, a spam report or an address
# that no longer exists turns off all but account emails for that person here too.
# The Mailjet account is shared with another site: events for its emails (another CustomID) are
# left alone. Every email we send is marked with a CustomID starting with CUSTOM_ID.
module MailjetEvent
  CUSTOM_ID = "reliefdb".freeze
  TURN_OFF = %w[unsub spam].freeze

  # Returns how many accounts were changed.
  def self.apply(event)
    return 0 unless event.is_a?(Hash)
    type = event["event"].to_s
    return 0 unless TURN_OFF.include?(type) || (type == "bounce" && ActiveModel::Type::Boolean.new.cast(event["hard_bounce"]))
    custom_id = event["CustomID"].to_s
    return 0 if custom_id.present? && !custom_id.start_with?(CUSTOM_ID)
    email = event["email"].to_s.strip.downcase
    return 0 if email.blank?
    users = User.where("LOWER(email) = ?", email).where(emails_off_at: nil)
    users.each { |user| user.update_email_preferences(all_off: true) }
    Rails.logger.info("Mailjet #{type}: turned email off for #{users.size} #{"account".pluralize(users.size)}") if users.any?
    users.size
  end
end
