# Daily trash purge (TrashPurgeJob) in the web server process: the app has no separate job
# runner or cron. TRASH_PURGE_SCHEDULER=0 turns it off.
Rails.application.config.after_initialize do
  if defined?(Rails::Server) && !Rails.env.test? && ENV["TRASH_PURGE_SCHEDULER"] != "0"
    TrashPurgeJob.start_scheduler
  end
end
