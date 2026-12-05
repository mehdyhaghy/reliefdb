# Deletes facilities and items that have been in the trash for Archivable::TRASH_DAYS days,
# with their needs, availability and links (Archivable#purge!). The app has no separate job
# runner: each web process checks hourly and runs it once a day (see config/initializers/trash_purge.rb).
# Run it by hand with bin/rails trash:purge.
class TrashPurgeJob < ApplicationJob
  queue_as :default

  MODELS = [ Shelter, Item ].freeze
  CHECK_EVERY = 1.hour
  # Shared by every app process through the cache (Valkey in production).
  LAST_RUN_KEY = "trash_purge:last_run".freeze

  # Returns how many records were deleted.
  def perform(now = Time.current)
    count = 0
    MODELS.each do |model|
      model.trash_expired(now).find_each do |record|
        record.purge!
        count += 1
      end
    end
    Rails.logger.info("Trash purge: deleted #{count} expired #{"record".pluralize(count)}.") if count.positive?
    count
  end

  # Once a day across all processes (web and the deploy standby share the cache).
  def self.run_if_due
    return unless Rails.cache.write(LAST_RUN_KEY, Time.current.iso8601, expires_in: 23.hours, unless_exist: true)
    perform_now
  end

  def self.start_scheduler
    Thread.new do
      Thread.current.name = "trash-purge"
      loop do
        sleep CHECK_EVERY
        begin
          Rails.application.executor.wrap { run_if_due }
        rescue StandardError => e
          Rails.logger.error("Trash purge failed: #{e.class}: #{e.message}")
        end
      end
    end
  end
end
