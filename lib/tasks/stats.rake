namespace :stats do
  desc "Read new access log lines into Admin › Visitor stats (the web server also does this every 5 minutes)"
  task ingest: :environment do
    added = VisitorStatsJob.perform_now
    puts "Added #{added} page #{"view".pluralize(added)}."
  end

  desc "Mark as staff the past visits from the staff addresses in Admin › Settings that are still in the access logs"
  task mark_staff_ips: :environment do
    puts "Marked #{VisitorLogIngest.new.mark_staff_ips} visits as staff."
  end
end
