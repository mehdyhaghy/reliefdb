namespace :ip_country do
  desc "Download IP-to-country ranges (sapics/ip-location-db user-country, PDDL) into the database"
  task update: :environment do
    puts "Loaded #{IpCountryRange.update!(logger: Logger.new($stdout))} ranges."
  end

  desc "Download IP-to-country ranges when missing or older than 30 days"
  task update_if_stale: :environment do
    if IpCountryRange.stale?
      puts "Loaded #{IpCountryRange.update!} ranges."
    else
      puts "IP country ranges are up to date."
    end
  end
end
