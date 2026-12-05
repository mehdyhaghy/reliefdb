# Sets Country = US on old facilities that have no country or state but whose address shows they
# are in the US (bug bash 261011-97). Dry run by default: it prints what it would change.
#   bin/rails runner script/fill_us_country.rb           # report only
#   APPLY=1 bin/rails runner script/fill_us_country.rb   # report and update
# Evidence used to set the country:
#   address: a US state code followed by a ZIP ("Acton, MA 01720"), or "USA"/"United States"
#   city:    the city appears in our data only with Country = US
#   map:     its map position is inside the US
# Phone numbers alone are only reported (NANP numbers include Canada and the Caribbean).
STATES = (Country::US_STATES + Country::US_TERRITORIES).join("|")
ADDRESS_US = /\b(?:#{STATES})\.?,?\s+\d{5}(?:-\d{4})?\b|\b(?:U\.?S\.?A\.?|United States)\b/
PHONE_NANP = /(?:\+?1[\s.-]?)?\(?\b([2-9]\d{2})\)?[\s.-]*\d{3}[\s.-]*\d{4}\b/
# Contiguous US, Alaska, Hawaii, Puerto Rico (rough boxes).
US_BOXES = [ [ 24.4, 49.5, -125.0, -66.9 ], [ 51.0, 71.5, -180.0, -129.9 ], [ 18.8, 22.4, -160.5, -154.7 ], [ 17.8, 18.6, -67.4, -65.2 ] ].freeze

apply = ENV["APPLY"] == "1"
scope = Shelter.unscoped.where("COALESCE(TRIM(country), '') = '' AND COALESCE(TRIM(state), '') = ''")
towns = Shelter.unscoped.where("TRIM(COALESCE(town, '')) <> ''").where.not(country: [ nil, "" ])
               .group("LOWER(TRIM(town))").pluck(Arel.sql("LOWER(TRIM(town))"), Arel.sql("ARRAY_AGG(DISTINCT country)")).to_h

found, phone_only, skipped = [], [], []
scope.find_each do |shelter|
  text = [ shelter.address, shelter.town ].join(" ")
  mapped = shelter.latitude.present? && shelter.longitude.present?
  in_us = mapped && US_BOXES.any? { |s, n, w, e| shelter.latitude.between?(s, n) && shelter.longitude.between?(w, e) }
  town_countries = towns[shelter.town.to_s.strip.downcase] if shelter.town.present?
  # A map position outside the US, or a city we only know abroad, wins over a US mailing address.
  next skipped << [ shelter, "map outside the US: #{shelter.latitude.round(3)}, #{shelter.longitude.round(3)}" ] if mapped && !in_us
  next skipped << [ shelter, "city #{shelter.town.strip} is #{town_countries.join('/')} in our data" ] if town_countries && !town_countries.include?("US")
  reason =
    if (match = text.match(ADDRESS_US)) then "address: #{match[0].squish}"
    elsif town_countries == [ "US" ] then "city: #{shelter.town.strip} (only US in our data)"
    elsif in_us then "map: #{shelter.latitude.round(3)}, #{shelter.longitude.round(3)}"
    end
  if reason
    found << [ shelter, reason ]
  elsif (phone = %w[main_phone mgt_phone supply_phone].map { |field| shelter.read_attribute(field) }.join(" ").match(PHONE_NANP))
    phone_only << [ shelter, "phone: #{phone[0].squish}" ]
  end
end

line = ->(shelter, reason) { puts "  #{shelter.id} | #{shelter.name.to_s.squish.first(60)} | status=#{shelter.read_attribute(:status)} | #{reason}" }
puts "Facilities with no country and no state: #{scope.count}"
puts "\nUS by address, city or map (#{found.size})#{apply ? ': setting Country = US' : ''}"
found.each { |shelter, reason| line.(shelter, reason) }
puts "\nOutside the US, not changed (#{skipped.size})"
skipped.each { |shelter, reason| line.(shelter, reason) }
puts "\nOnly a US/Canada-style phone number (#{phone_only.size}), not changed"
phone_only.each { |shelter, reason| line.(shelter, reason) }

if apply && found.any?
  updated = Shelter.unscoped.where(id: found.map { |shelter, _| shelter.id }).update_all(country: "US")
  Rails.cache.delete_matched("map-points/*") rescue nil
  puts "\nUpdated #{updated} facilities."
end
