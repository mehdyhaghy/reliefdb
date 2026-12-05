namespace :trash do
  desc "Delete facilities and items that have been in the trash for 30 days (the web server also does this daily)"
  task purge: :environment do
    count = TrashPurgeJob.perform_now
    puts "Deleted #{count} #{"record".pluralize(count)} from the trash."
  end
end
