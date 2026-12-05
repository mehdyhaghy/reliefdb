# Read-only report: how many open facilities the public lists show but the map can't place, and what
# address they have (bug bash 261011-20). Same rules as the public list and map: closed, archived and
# private types are left out.
#   bin/rails runner script/report_unmapped_facilities.rb
listed = Shelter.not_closed.where.not(facility_type: MapController::PRIVATE_TYPES)
mapped = listed.where.not(latitude: nil).where.not(longitude: nil).where.not(latitude: 0, longitude: 0)
unmapped = listed.where.not(id: mapped.select(:id))

puts "Listed: #{listed.count} · on the map: #{mapped.count} · not on the map: #{unmapped.count}"
puts "On the map by precision: #{mapped.group(:geocode_precision).count.sort_by { |_, n| -n }.to_h}"

blank = ->(column) { "NULLIF(TRIM(shelters.#{column}::text), '') IS NULL" }
groups = {
  "street address" => unmapped.where.not(blank.("address")),
  "city, no street" => unmapped.where(blank.("address")).where.not(blank.("town")),
  "ZIP only" => unmapped.where(blank.("address")).where(blank.("town")).where.not(zip: [ nil, 0 ]),
  "state only" => unmapped.where(blank.("address")).where(blank.("town")).where(zip: [ nil, 0 ]).where.not(blank.("state")),
  "country only" => unmapped.where(blank.("address")).where(blank.("town")).where(zip: [ nil, 0 ]).where(blank.("state")).where.not(blank.("country")),
  "no address at all" => unmapped.where(blank.("address")).where(blank.("town")).where(zip: [ nil, 0 ]).where(blank.("state")).where(blank.("country"))
}
groups.each do |label, scope|
  puts "  #{label}: #{scope.count}"
  scope.order(updated_at: :desc).limit(5).pluck(:id, :name, :town, :state, :country).each { |row| puts "    #{row.join(" | ")}" }
end
puts "Not on the map, updated in the last 2 years: #{unmapped.where(updated_at: 2.years.ago..).count}"
