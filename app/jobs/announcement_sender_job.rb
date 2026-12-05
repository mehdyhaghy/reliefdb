# Sends announcements a few emails at a time, within SiteSetting#email_daily_limit a day (the free
# Mailjet plan is shared with account emails). The app has no separate job runner: each web
# process checks every minute (config/initializers/announcement_sender.rb). Each recipient row is
# locked while it is sent (FOR UPDATE SKIP LOCKED), so two processes never email the same person.
# Run it by hand with bin/rails announcements:send.
class AnnouncementSenderJob < ApplicationJob
  queue_as :default

  CHECK_EVERY = 1.minute
  BATCH = 20
  MAX_ATTEMPTS = 3

  # Returns how many emails were sent.
  def perform(now = Time.current)
    sent = 0
    Announcement.where(status: "scheduled").where(scheduled_at: ..now).find_each do |announcement|
      announcement.start_sending!(by: announcement.sent_by || announcement.created_by)
    rescue Announcement::NotEditable
      next # another process started it first
    end
    Announcement.where(status: "sending").order(:started_at).each do |announcement|
      loop do
        room = AnnouncementSenderJob.room_today(now)
        break if room <= 0
        handled, delivered, stop = send_batch(announcement, [ room, BATCH ].min)
        sent += delivered
        return sent if stop
        break if handled.zero?
      end
      finish_if_done(announcement)
    end
    sent
  end

  # Emails still allowed today, in the site's time zone.
  def self.room_today(now = Time.current)
    SiteSetting.current.email_daily_limit.to_i - AnnouncementRecipient.sent_since(now.in_time_zone.beginning_of_day).count
  end

  def self.start_scheduler
    Thread.new do
      Thread.current.name = "announcement-sender"
      loop do
        sleep CHECK_EVERY
        begin
          Rails.application.executor.wrap { new.perform }
        rescue StandardError => e
          Rails.logger.error("Announcement sender failed: #{e.class}: #{e.message}")
        end
      end
    end
  end

  private

  # Sends up to limit pending emails. Returns [rows handled, emails sent, stop]: a refused address
  # fails at once; a mail server problem leaves the row for the next minute (failed after
  # MAX_ATTEMPTS) and stops sending until then.
  def send_batch(announcement, limit)
    handled = delivered = 0
    stop = false
    AnnouncementRecipient.transaction do
      rows = announcement.recipients.pending.order(:id).lock("FOR UPDATE SKIP LOCKED").limit(limit).includes(:user).to_a
      rows.each do |row|
        handled += 1
        user = row.user
        unless user && user.deleted == 0 && user.wants_email?(:announcements)
          row.update_columns(status: "skipped")
          next
        end
        begin
          AnnouncementMailer.with(announcement: announcement, user: user).announcement.deliver_now
          row.update_columns(status: "sent", sent_at: Time.current)
          delivered += 1
        rescue Net::SMTPFatalError, Net::SMTPSyntaxError => e
          row.update_columns(status: "failed", attempts: row.attempts + 1, error: AnnouncementSenderJob.error_text(e))
        rescue StandardError => e
          attempts = row.attempts + 1
          row.update_columns(status: attempts >= MAX_ATTEMPTS ? "failed" : "pending", attempts: attempts, error: AnnouncementSenderJob.error_text(e))
          Rails.logger.error("Announcement #{announcement.id}: sending paused: #{e.class}: #{e.message}")
          stop = true
          break
        end
      end
    end
    [ handled, delivered, stop ]
  end

  def self.error_text(error) = "#{error.class}: #{error.message}".first(300)

  def finish_if_done(announcement)
    announcement.with_lock do
      next unless announcement.status == "sending" && !announcement.recipients.pending.exists?
      announcement.update!(status: "sent", finished_at: Time.current)
    end
  end
end
