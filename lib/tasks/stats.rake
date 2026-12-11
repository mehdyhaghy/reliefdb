namespace :stats do
  desc "Read new access log lines into Admin › Visitor stats (the web server also does this every 5 minutes)"
  task ingest: :environment do
    added = VisitorStatsJob.perform_now
    puts "Added #{added} page #{"view".pluralize(added)}."
  end

  desc "Count the kept access logs again with the current rules (replaces the visits of the days they cover)"
  task rebuild: :environment do
    # The web server's import every 5 minutes waits while this runs (it takes the same lock), so
    # the minutes between the delete and the new read are not counted twice.
    abort "The 5-minute import is running; try again in a minute." unless Rails.cache.write(VisitorStatsJob::LOCK_KEY, "rebuild", expires_in: 3.hours, unless_exist: true)
    begin
      first_day, added = VisitorLogIngest.new.rebuild
      puts first_day ? "Rebuilt from #{first_day}: #{added} page #{"view".pluralize(added)}." : "No access logs found."
    ensure
      Rails.cache.delete(VisitorStatsJob::LOCK_KEY)
    end
  end

  desc "Mark as staff the past visits from the staff addresses in Admin › Settings that are still in the access logs"
  task mark_staff_ips: :environment do
    puts "Marked #{VisitorLogIngest.new.mark_staff_ips} visits as staff."
  end
end
