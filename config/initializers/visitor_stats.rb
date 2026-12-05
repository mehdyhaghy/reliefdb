# Visitor stats ingest (VisitorStatsJob) in the web server process, when Pingap's access log
# is mounted (VISITOR_LOG_DIR, /pingap-logs in production). VISITOR_STATS_SCHEDULER=0 turns it off.
Rails.application.config.after_initialize do
  if defined?(Rails::Server) && !Rails.env.test? && ENV["VISITOR_STATS_SCHEDULER"] != "0"
    VisitorStatsJob.start_scheduler
  end
end
