namespace :campaigns do
  desc "Turn legacy 'Support for Named Disaster: …' items into campaigns (DRY_RUN=1 to preview)"
  task convert_legacy_items: :environment do
    converter = LegacyCampaignConverter.new(logger: Logger.new($stdout))
    dry_run = ENV["DRY_RUN"] == "1"
    puts "Items to convert: #{converter.items.size}"
    result = converter.run(dry_run: dry_run)
    puts "#{dry_run ? 'Would create' : 'Created'} #{result.campaigns} campaigns and #{result.memberships} facility memberships; " \
         "#{dry_run ? 'would remove' : 'removed'} #{result.conditions_removed} records and #{result.items_removed} items."
    puts "Campaigns by status: #{Campaign.group(:status).count}" unless dry_run
  end
end

namespace :campaigns do
  desc "Turn legacy 'Affiliation: …' items into network campaigns (DRY_RUN=1 to preview; REPORT=path writes the plan as CSV)"
  task convert_affiliations: :environment do
    converter = AffiliationNetworkConverter.new(logger: Logger.new($stdout))
    rows = converter.plan
    File.write(ENV["REPORT"], converter.report(rows)) if ENV["REPORT"].present?
    puts "Affiliation items: #{rows.size}; by action: #{rows.group_by { _1[:action] }.transform_values(&:size)}"
    puts "New networks by status: #{rows.select { _1[:action] == 'network' }.group_by { _1[:status] }.transform_values(&:size)}; " \
         "editors only: #{rows.count { _1[:editors_only] }}"
    result = converter.run(dry_run: ENV["DRY_RUN"] == "1", rows: rows)
    puts "#{ENV['DRY_RUN'] == '1' ? 'Would make' : 'Made'} #{result.networks} networks (#{result.merged} merged into an existing campaign), " \
         "#{result.memberships} memberships; #{result.removed} items only removed; #{result.records_removed} records removed."
  end
end

namespace :campaigns do
  desc "Merge campaign FROM into INTO (ids), renamed to NAME if given; DRY_RUN=1 to preview (bug bash 261018-006)"
  task merge: :environment do
    from = Campaign.find(ENV.fetch("FROM"))
    into = Campaign.find(ENV.fetch("INTO"))
    both = into.memberships.where(shelter_id: from.memberships.select(:shelter_id)).count
    puts "#{into.id} #{into.name} (#{into.slug}): #{into.memberships.count} facilities"
    puts "#{from.id} #{from.name} (#{from.slug}): #{from.memberships.count} facilities, #{both} in both"
    if ENV["DRY_RUN"] == "1"
      puts "Would move #{from.memberships.count - both} facilities, remove #{from.id}#{" and rename to #{ENV['NAME']}" if ENV['NAME'].present?}."
    else
      moved = into.absorb!(from, name: ENV["NAME"])
      into.reload
      puts "Moved #{moved} facilities; #{from.id} removed. Now #{into.id} #{into.name} (#{into.slug}): #{into.memberships.count} facilities."
    end
  end
end
