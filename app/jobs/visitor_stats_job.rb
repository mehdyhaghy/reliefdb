# Reads new access log lines into Admin › Visitor stats (VisitorLogIngest). Like the trash
# purge, it runs in the web server process: every few minutes, in one process at a time
# (web and the deploy standby share the cache). Run it by hand with bin/rails stats:ingest.
class VisitorStatsJob < ApplicationJob
  queue_as :default

  CHECK_EVERY = 5.minutes
  LOCK_KEY = "visitor_stats:ingest".freeze

  def perform
    added = VisitorLogIngest.new.run
    Rails.logger.info("Visitor stats: #{added} page #{"view".pluralize(added)} added.") if added.positive?
    added
  end

  def self.run_if_due
    return unless VisitorLogIngest.available?
    return unless Rails.cache.write(LOCK_KEY, Time.current.iso8601, expires_in: CHECK_EVERY - 30.seconds, unless_exist: true)
    perform_now
  end

  def self.start_scheduler
    Thread.new do
      Thread.current.name = "visitor-stats"
      loop do
        sleep CHECK_EVERY
        begin
          Rails.application.executor.wrap { run_if_due }
        rescue StandardError => e
          Rails.logger.error("Visitor stats failed: #{e.class}: #{e.message}")
        end
      end
    end
  end
end
