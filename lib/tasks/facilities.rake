namespace :facilities do
  desc "Archive junk facilities and fill missing states/countries (dry run; APPLY=1 to save)"
  task cleanup: :environment do
    apply = ENV["APPLY"] == "1"
    result = FacilityCleanup.new(apply: apply).run
    label = ->(shelter) { "##{shelter.id} #{shelter.name.to_s.squish.truncate(70)}" }
    puts apply ? "Applied changes." : "Dry run: nothing saved. Run with APPLY=1 to save."
    puts "\nArchived (#{result.archived.size}):"
    result.archived.each { |shelter| puts "  #{label.call(shelter)}" }
    puts "\nState filled (#{result.states.size}):"
    result.states.each { |shelter, state, source| puts "  #{state} from #{source}: #{label.call(shelter)}" }
    puts "\nCountry filled from region (#{result.countries.size}):"
    result.countries.each { |shelter, country| puts "  #{country}: #{label.call(shelter)} (#{shelter.region})" }
    puts "\nStill without a state, please check (#{result.unresolved.size}):"
    result.unresolved.each { |shelter| puts "  #{label.call(shelter)} | #{shelter.town} #{shelter.zip} | #{shelter.address.to_s.squish.truncate(60)}" }
    puts "\nNames that mention delete/duplicate/test, left in place (#{result.review.size}):"
    result.review.each { |shelter| puts "  #{label.call(shelter)}" }
  end

  desc "Set back to Unknown the Temporary the facility form chose by itself (dry run; APPLY=1 to save, HISTORY_USER=login)"
  task repair_temp_perm: :environment do
    apply = ENV["APPLY"] == "1"
    user = MapPositions.history_user(ENV["HISTORY_USER"])
    abort "No admin user found to record the facility history; set HISTORY_USER=<login or email>." if apply && user.nil?
    shelters = TempPermRepair.new(apply: apply, user: user).run
    puts apply ? "Set #{shelters.size} facilities back to Unknown, recorded as #{user.login}:" : "Dry run: #{shelters.size} facilities would go back to Unknown. Run with APPLY=1 to save."
    shelters.each { |shelter| puts "  ##{shelter.id} #{shelter.name.to_s.squish.truncate(70)} (created #{shelter.created_at&.to_date})" }
  end
end
