# Read-only report: why given facilities may not show in the Facilities list (bug bash 261016-033).
#   bin/rails runner script/report_facilities_state.rb 290 804
ids = (ARGV.presence || %w[290 804]).map(&:to_i)
Shelter.unscoped.where(id: ids).order(:id).each do |shelter|
  puts "== #{shelter.id} #{shelter.name}"
  puts "   status #{shelter[:status].inspect} (#{Shelter::Status.levels[shelter[:status]]}) · type #{shelter[:facility_type].inspect} (#{Shelter::FacilityType.levels[shelter[:facility_type]]})"
  puts "   archived_at #{shelter.archived_at.inspect} by #{shelter.archived_by_id.inspect} · trashed_at #{shelter.try(:trashed_at).inspect} · updated #{shelter.updated_at}"
  puts "   country #{shelter.country.inspect} state #{shelter.state.inspect} town #{shelter.town.inspect}"
  History.where(objtype: "Shelter", objid: shelter.id).order(timestamp: :desc).limit(5).each do |h|
    puts "   history #{h.timestamp} by #{User.find_by(id: h.updated_by_id)&.login} #{h.update_desc.to_s.squish[0, 100]}"
  end
end
missing = ids - Shelter.unscoped.where(id: ids).pluck(:id)
puts "Not found: #{missing.join(", ")}" if missing.any?
