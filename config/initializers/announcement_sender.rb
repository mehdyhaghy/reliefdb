# Announcement emails (AnnouncementSenderJob) are sent from the web server process: the app has
# no separate job runner or cron. ANNOUNCEMENT_SENDER=0 turns it off.
Rails.application.config.after_initialize do
  if defined?(Rails::Server) && !Rails.env.test? && ENV["ANNOUNCEMENT_SENDER"] != "0"
    AnnouncementSenderJob.start_scheduler
  end
end
