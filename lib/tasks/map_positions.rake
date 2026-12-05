namespace :map_positions do
  desc "List map positions outside the facility's state or country, as CSV (count on stderr)"
  task report: :environment do
    changes = MapPositionRepair.new.changes
    $stderr.puts "Map position problems: #{changes.size} #{changes.map(&:action).tally.to_h}"
    puts MapPositions.csv(changes)
  end

  desc "Fix map positions outside the facility's state or country (dry run; APPLY=1 to save, ONLY=id,id to limit, GEOCODE=0 to skip the new lookups, HISTORY_USER=login)"
  task fix: :environment do
    apply = ENV["APPLY"] == "1" && ENV["DRY_RUN"] != "1"
    user = MapPositions.history_user(ENV["HISTORY_USER"])
    abort "No admin user found to record the facility history; set HISTORY_USER=<login or email>." if apply && user.nil?
    only = ENV["ONLY"].to_s.split(",").map(&:strip).reject(&:blank?).presence
    repair = MapPositionRepair.new(apply: apply, user: user, geocode: ENV["GEOCODE"] != "0", only: only,
                                   logger: Logger.new($stdout, formatter: ->(*, message) { "#{message}\n" }))
    planned = repair.changes
    puts apply ? "Applying #{planned.size} changes as #{user.login}." : "Dry run: nothing saved. Run with APPLY=1 to save."
    planned.each { |change| puts MapPositions.line(change) }
    result = repair.run if apply
    counts = planned.map(&:action).tally
    puts "\nSummary (#{apply ? 'applied' : 'planned'}):"
    MapPositionRepair::ACTIONS.each { |action, label| puts "  #{label}: #{counts.fetch(action, 0)}" }
    if result
      puts "  skipped, changed meanwhile: #{result.skipped.size}" if result.skipped.any?
      puts "  new lookups: #{result.geocode_stats.to_h.inspect}" unless result.geocode_stats.empty?
      puts "  still without a position: #{Shelter.where(id: planned.select { _1.action == :clear }.map { _1.shelter.id }, latitude: nil).count}"
    elsif counts[:clear].to_i.positive?
      puts "  new lookups: at least #{(counts[:clear] * 1.1 / 60).ceil} minutes at one a second"
    end
  end
end

module MapPositions
  def self.history_user(name)
    return User.find_by(login: name) || User.find_by(email: name) if name.present?
    User.where(priv_admin: true).order(:id).first
  end

  def self.line(change)
    shelter = change.shelter
    place = [ shelter.town.to_s.strip.presence, shelter.state.to_s.strip.presence, shelter.country.presence ].compact.join(", ")
    to = change.to.is_a?(Array) ? change.to.join(",") : change.to
    "##{shelter.id} #{shelter.name.to_s.squish.truncate(50)} (#{place}) at #{change.from.join(',')}: " \
      "#{MapPositionRepair::ACTIONS[change.action]}#{" → #{to}" if to}; #{change.reason}"
  end

  def self.csv(changes)
    CSV.generate do |csv|
      csv << %w[id name town state country zip latitude longitude geocode_source geocode_precision problem fix new_value]
      changes.each do |change|
        s = change.shelter
        csv << [ s.id, s.name.to_s.squish, s.town.to_s.strip, s.state, s.country, s.zip,
                 *change.from, s.geocode_source, s.geocode_precision, change.reason, MapPositionRepair::ACTIONS[change.action],
                 change.to.is_a?(Array) ? change.to.join(",") : change.to ]
      end
    end
  end
end
