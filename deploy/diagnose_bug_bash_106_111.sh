#!/bin/sh
# Read-only report for bug bash items 261011-106 (campaign missing from "Join campaign"),
# 107 (Nepal search finds nothing on the map) and 111 (facility in Ayer, MA).
# From a dev machine: ssh -i "$SSH_KEY" "$HOST" "sh -s" < deploy/diagnose_bug_bash_106_111.sh
set -eu
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
dc="docker compose --env-file .env.production -f deploy/docker-compose.prod.yml"

$dc exec -T web bin/rails runner - <<'RUBY'
puts "== Queue adapter: #{ActiveJob::Base.queue_adapter.class.name}"

puts "\n== 106: campaigns (newest 8)"
Campaign.order(created_at: :desc).limit(8).each do |c|
  puts [ c.id, c.name, c.status, c.started_on, c.created_at.utc.iso8601, "members=#{c.memberships.count}" ].join(" | ")
end
s = Shelter.find_by(id: 10738)
if s
  puts "shelter 10738: #{s.name} | archived=#{s.archived?} | joined=#{s.campaign_memberships.map(&:campaign_id).inspect}"
  puts "join list would offer: #{Campaign.current.where.not(id: s.campaign_memberships.select(:campaign_id)).order(:name).pluck(:name).grep(/nepal/i).inspect}"
end

puts "\n== 107: Nepal facilities"
Shelter.where("UPPER(country) = 'NP' OR name ILIKE '%nepal%' OR town ILIKE '%nepal%'").order(:id).each do |f|
  puts [ f.id, f.name.first(50), f.town, f.state, f.country, f.latitude, f.longitude, f.geocode_source, f.geocode_precision,
         f.geocoded_at&.utc&.iso8601, "status=#{f.read_attribute(:status)}", "type=#{f.read_attribute(:facility_type)}", f.updated_at.utc.iso8601 ].join(" | ")
end
puts "codes_named('Nepal') = #{Country.codes_named('Nepal').inspect}"

puts "\n== 111: facilities in or near Ayer, MA"
Shelter.where("town ~* '\\mayer\\M' OR address ~* '\\mayer\\M' OR (latitude BETWEEN 42.53 AND 42.59 AND longitude BETWEEN -71.62 AND -71.55)").order(:id).each do |f|
  puts [ f.id, f.name.first(50), "town=#{f.town.inspect}", "state=#{f.state.inspect}", "zip=#{f.read_attribute(:zip).inspect}",
         "address=#{f.address.to_s.tr("\r\n", '  ').first(60).inspect}", f.geocode_precision, f.updated_at.utc.iso8601 ].join(" | ")
end

puts "\n== Facilities still without a map position: #{FacilityGeocoder.missing.count}"
puts "   changed in the last 3 days: #{FacilityGeocoder.missing.where('updated_at > ?', 3.days.ago).pluck(:id).inspect}"
RUBY
