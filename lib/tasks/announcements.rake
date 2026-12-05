namespace :announcements do
  desc "Send announcement emails that are due, within today's limit (the web server also does this every minute)"
  task send: :environment do
    count = AnnouncementSenderJob.perform_now
    puts "Sent #{count} announcement #{"email".pluralize(count)}."
  end
end
