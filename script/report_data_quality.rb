# Read-only data quality checks behind the bug bash sheet's "data quality" tab. Writes CSVs to
# DQ_OUT (default /tmp/dq). No database writes.
#   DQ_OUT=/tmp/dq bin/rails runner script/report_data_quality.rb
require "csv"
OUT = ENV.fetch("DQ_OUT", "/tmp/dq").tap { FileUtils.mkdir_p(it) }
TOL = 0.15

# [min_lat, max_lat, min_lng, max_lng]
STATE_BOX = {
  "AL" => [ 30.1, 35.1, -88.5, -84.9 ], "AK" => [ 51.2, 71.5, -180, -129.9 ], "AZ" => [ 31.3, 37.0, -114.9, -109.0 ],
  "AR" => [ 33.0, 36.5, -94.7, -89.6 ], "CA" => [ 32.5, 42.0, -124.5, -114.1 ], "CO" => [ 36.99, 41.0, -109.1, -102.0 ],
  "CT" => [ 40.95, 42.05, -73.75, -71.78 ], "DE" => [ 38.45, 39.84, -75.8, -75.04 ], "DC" => [ 38.79, 39.0, -77.12, -76.9 ],
  "FL" => [ 24.4, 31.0, -87.7, -80.0 ], "GA" => [ 30.35, 35.0, -85.6, -80.8 ], "HI" => [ 18.9, 22.25, -160.3, -154.8 ],
  "ID" => [ 42.0, 49.0, -117.25, -111.0 ], "IL" => [ 36.97, 42.51, -91.52, -87.0 ], "IN" => [ 37.77, 41.77, -88.1, -84.78 ],
  "IA" => [ 40.37, 43.5, -96.64, -90.14 ], "KS" => [ 36.99, 40.0, -102.05, -94.59 ], "KY" => [ 36.5, 39.15, -89.57, -81.96 ],
  "LA" => [ 28.9, 33.02, -94.05, -88.8 ], "ME" => [ 43.06, 47.46, -71.08, -66.95 ], "MD" => [ 37.9, 39.72, -79.49, -75.05 ],
  "MA" => [ 41.24, 42.89, -73.51, -69.93 ], "MI" => [ 41.7, 48.3, -90.42, -82.41 ], "MN" => [ 43.5, 49.38, -97.24, -89.49 ],
  "MS" => [ 30.17, 35.0, -91.66, -88.1 ], "MO" => [ 35.99, 40.61, -95.77, -89.1 ], "MT" => [ 44.36, 49.0, -116.05, -104.04 ],
  "NE" => [ 40.0, 43.0, -104.05, -95.31 ], "NV" => [ 35.0, 42.0, -120.0, -114.04 ], "NH" => [ 42.7, 45.31, -72.56, -70.6 ],
  "NJ" => [ 38.93, 41.36, -75.56, -73.89 ], "NM" => [ 31.33, 37.0, -109.05, -103.0 ], "NY" => [ 40.5, 45.02, -79.76, -71.85 ],
  "NC" => [ 33.84, 36.59, -84.32, -75.46 ], "ND" => [ 45.94, 49.0, -104.05, -96.55 ], "OH" => [ 38.4, 42.3, -84.82, -80.52 ],
  "OK" => [ 33.62, 37.0, -103.0, -94.43 ], "OR" => [ 41.99, 46.29, -124.57, -116.46 ], "PA" => [ 39.72, 42.27, -80.52, -74.69 ],
  "RI" => [ 41.15, 42.02, -71.86, -71.12 ], "SC" => [ 32.03, 35.22, -83.35, -78.54 ], "SD" => [ 42.48, 45.95, -104.06, -96.44 ],
  "TN" => [ 34.98, 36.68, -90.31, -81.65 ], "TX" => [ 25.84, 36.5, -106.65, -93.51 ], "UT" => [ 37.0, 42.0, -114.05, -109.04 ],
  "VT" => [ 42.73, 45.02, -73.44, -71.46 ], "VA" => [ 36.54, 39.47, -83.68, -75.24 ], "WA" => [ 45.54, 49.0, -124.85, -116.92 ],
  "WV" => [ 37.2, 40.64, -82.64, -77.72 ], "WI" => [ 42.49, 47.08, -92.89, -86.25 ], "WY" => [ 40.99, 45.01, -111.06, -104.05 ],
  "PR" => [ 17.88, 18.52, -67.95, -65.22 ], "VI" => [ 17.67, 18.42, -65.09, -64.56 ], "GU" => [ 13.23, 13.66, 144.6, 144.96 ],
  "AS" => [ -14.6, -11.0, -171.1, -168.1 ], "MP" => [ 14.1, 20.6, 144.8, 146.1 ]
}.freeze
COUNTRY_BOX = {
  "HT" => [ 18.0, 20.1, -74.5, -71.6 ], "PK" => [ 23.6, 37.1, 60.8, 77.9 ], "JP" => [ 24.0, 45.6, 122.9, 146.0 ],
  "NZ" => [ -47.4, -34.3, 166.3, 178.6 ], "IN" => [ 6.7, 35.7, 68.1, 97.4 ], "CL" => [ -56, -17.5, -75.7, -66.4 ],
  "PH" => [ 4.5, 21.2, 116.9, 126.7 ], "AU" => [ -43.7, -10.6, 113.1, 153.7 ], "CA" => [ 41.6, 83.2, -141, -52.6 ],
  "ID" => [ -11.0, 6.1, 95.0, 141.1 ], "GB" => [ 49.8, 60.9, -8.7, 1.8 ], "DO" => [ 17.5, 20.0, -72.1, -68.3 ],
  "BR" => [ -33.8, 5.3, -74.0, -34.7 ], "MX" => [ 14.5, 32.8, -118.4, -86.7 ], "BD" => [ 20.6, 26.7, 88.0, 92.7 ],
  "SG" => [ 1.15, 1.48, 103.6, 104.1 ], "ES" => [ 27.6, 43.8, -18.2, 4.4 ], "CN" => [ 18, 53.6, 73.5, 134.8 ],
  "BZ" => [ 15.9, 18.5, -89.25, -87.5 ], "MM" => [ 9.6, 28.6, 92.2, 101.2 ], "NL" => [ 50.75, 53.6, 3.3, 7.25 ],
  "PS" => [ 31.2, 32.6, 34.2, 35.6 ], "TR" => [ 35.8, 42.1, 26, 44.8 ], "AF" => [ 29.4, 38.5, 60.5, 74.9 ],
  "US" => [ 18.9, 71.5, -180, -66.9 ]
}.freeze
US_ALL = (Country::US_STATES + Country::US_TERRITORIES).freeze

def inbox?(box, lat, lng, tol = TOL)
  box && lat.between?(box[0] - tol, box[1] + tol) && lng.between?(box[2] - tol, box[3] + tol)
end

def states_at(lat, lng) = STATE_BOX.select { |_, b| inbox?(b, lat, lng, 0) }.keys
def countries_at(lat, lng) = COUNTRY_BOX.select { |k, b| k != "US" && inbox?(b, lat, lng, 0) }.keys

def km(a1, o1, a2, o2)
  r = Math::PI / 180
  d = Math.sin((a2 - a1) * r / 2)**2 + Math.cos(a1 * r) * Math.cos(a2 * r) * Math.sin((o2 - o1) * r / 2)**2
  12742 * Math.asin(Math.sqrt(d))
end

def median(xs) = xs.sort[xs.size / 2]

HEAD = %w[id name town state country lat lng geocode_source precision status updated_at issue suggested_fix].freeze
def row(s, issue, fix) = [ s.id, s.name, s.town, s.state, s.country, s.latitude, s.longitude, s.geocode_source, s.geocode_precision, s.read_attribute("status"), s.updated_at&.to_date, issue, fix ]
def write(name, rows)
  CSV.open(File.join(OUT, "#{name}.csv"), "w") { |c| c << HEAD; rows.each { |r| c << r } }
  puts "#{name}: #{rows.size}"
end

shelters = Shelter.all.to_a # default scope: not archived
puts "facilities: #{shelters.size}"
st = ->(s) { s.state.to_s.strip.upcase }
ctry = ->(s) { c = s.country.to_s.strip.upcase; c.blank? && US_ALL.include?(st.(s)) ? "US" : c }
key = ->(s) { [ s.town.to_s.strip.downcase.squeeze(" "), st.(s), ctry.(s) ] }
with_coords = shelters.select { |s| s.latitude && s.longitude }

coord_count = with_coords.group_by { |s| [ s.latitude.to_f.round(5), s.longitude.to_f.round(5) ] }.transform_values(&:size)

# Town reference points: median of facilities in the same town/state that are inside their state/country box.
in_region = lambda do |s|
  lat, lng = s.latitude.to_f, s.longitude.to_f
  c = ctry.(s)
  c == "US" ? inbox?(STATE_BOX[st.(s)], lat, lng) : inbox?(COUNTRY_BOX[c], lat, lng)
end
town_ref = with_coords.select { |s| s.town.present? && in_region.(s) }.group_by(&key).transform_values do |list|
  pts = list.map { |s| [ s.latitude.to_f.round(4), s.longitude.to_f.round(4) ] }.uniq
  [ median(list.map { _1.latitude.to_f }), median(list.map { _1.longitude.to_f }), list.size, pts.size ]
end

# ---------- 1. outside state / country ----------
wrong = []
with_coords.each do |s|
  lat, lng = s.latitude.to_f, s.longitude.to_f
  c = ctry.(s)
  box = c == "US" ? STATE_BOX[st.(s)] : COUNTRY_BOX[c]
  next if box.nil? || inbox?(box, lat, lng)
  causes = []
  fix = nil
  found = states_at(lat, lng)
  found_c = countries_at(lat, lng)
  if lat.abs < 1 && lng.abs < 1
    causes << "zero_point (0,0)"
  elsif inbox?(box, lng, lat)
    causes << "lat_lng_swapped"; fix = "swap to #{lng},#{lat}"
  elsif inbox?(box, lat, -lng)
    causes << "longitude_sign_flipped"; fix = "set longitude #{-lng}"
  elsif inbox?(box, -lat, lng)
    causes << "latitude_sign_flipped"; fix = "set latitude #{-lat}"
  elsif c == "US" && found.any?
    causes << "in_other_state #{found.join('/')}"
  elsif c != "US" && (found.any? || found_c.any?)
    causes << "in_other_country #{(found.any? ? [ 'US' ] : found_c).join('/')}"
  else
    causes << "outside_any_known_region"
  end
  n = coord_count[[ lat.round(5), lng.round(5) ]]
  causes << "shared_point x#{n}" if n >= 5
  ref = town_ref[key.(s)]
  if ref && fix.nil?
    fix = "re-geocode; #{ref[2]} other facilities in same city sit near #{ref[0].round(4)},#{ref[1].round(4)}"
  end
  fix ||= "re-geocode with FacilityGeocoder (clear coordinates)"
  dist = km(lat, lng, (box[0] + box[1]) / 2, (box[2] + box[3]) / 2).round
  wrong << row(s, "#{causes.join('; ')}; ~#{dist} km from #{c == 'US' ? st.(s) : c} centre", fix) + [ dist ]
end
wrong.sort_by! { -_1.last }
write("1_outside_state_or_country", wrong.map { _1[0..-2] })
puts wrong.map { _1[11].split(";").first.split(" ").first }.tally.inspect
puts wrong.group_by { [ _1[7], _1[8] ] }.transform_values(&:size).inspect
puts wrong.group_by { _1[3] }.transform_values(&:size).sort_by { -_2 }.first(15).inspect
$wrong = wrong

# 1b. inside its state but far from the other facilities of the same city (>= 3 peers at >= 2 distinct points)
outliers = []
with_coords.each do |s|
  next unless s.town.present? && in_region.(s)
  ref = town_ref[key.(s)]
  next unless ref && ref[2] >= 4
  d = km(s.latitude.to_f, s.longitude.to_f, ref[0], ref[1])
  next unless d > 60
  outliers << row(s, "in its state but #{d.round} km from #{ref[2] - 1} other facilities of #{s.town}", "check address; re-geocode, or use #{ref[0].round(4)},#{ref[1].round(4)}") + [ d ]
end
outliers.sort_by! { -_1.last }
write("1b_far_from_same_city", outliers.map { _1[0..-2] })

# ---------- 2. shared coordinates ----------
groups = with_coords.group_by { |s| [ s.latitude.to_f.round(5), s.longitude.to_f.round(5) ] }.select { |_, l| l.size >= 5 }
shared = []
summary = []
groups.sort_by { -_2.size }.each do |(lat, lng), list|
  towns = list.map(&key).tally
  srcs = list.map { "#{_1.geocode_source}/#{_1.geocode_precision}" }.tally
  norm = ->(t) { I18n.transliterate(t.to_s).downcase.gsub(/[^a-z]/, "")[0, 8] }
  named = list.map { norm.(_1.town) }.reject(&:blank?).uniq
  same_town = named.size <= 1
  states = list.map { st.(_1) }.reject(&:blank?).uniq
  outside = list.count { !in_region.(_1) }
  verdict = if lat.abs < 1 && lng.abs < 1 then "UNEXPECTED: (0,0)"
  elsif outside > 0 then "UNEXPECTED: point is outside the state/country of #{outside} of them"
  elsif same_town && list.all? { %w[town region].include?(_1.geocode_precision) } then (towns.keys.first[0].blank? ? "expected: state/country centre (no city given)" : "expected: city centre of #{towns.keys.first[0]}")
  elsif same_town then "probably ok: same city #{towns.keys.first[0]} (may be one building/campus or city centre)"
  elsif states.size > 1 then "UNEXPECTED: #{states.size} states share one point"
  else "check: #{towns.size} different cities share one point"
  end
  summary << [ lat, lng, list.size, towns.size, states.join(" "), srcs.map { "#{_1[0]}=#{_1[1]}" }.join(" "), towns.sort_by { -_2 }.first(5).map { "#{_1[0][0]}/#{_1[0][1]}=#{_1[1]}" }.join(" | "), verdict ]
  next if verdict.start_with?("expected")
  list.each { |s| shared << row(s, "shares #{lat},#{lng} with #{list.size - 1} others; #{verdict}", same_town ? "fine if city-level; re-geocode by street address for precision" : "re-geocode with FacilityGeocoder") }
end
CSV.open(File.join(OUT, "2_shared_points_summary.csv"), "w") { |c| c << %w[lat lng facilities cities states sources top_cities verdict]; summary.each { c << _1 } }
puts "2 summary groups: #{summary.size}"; summary.first(25).each { p _1 }
write("2_shared_points_unexpected", shared)

# ---------- 3. other problems ----------
bad_state = shelters.select { |s| ctry.(s) == "US" && !US_ALL.include?(st.(s)) }.map do |s|
  v = st.(s)
  guess = Country::US_STATE_NAMES.key(Country::US_STATE_NAMES.values.find { _1.casecmp?(s.state.to_s.strip) })
  coord_guess = s.latitude ? states_at(s.latitude.to_f, s.longitude.to_f).join("/") : nil
  row(s, v.blank? ? "blank state on US facility" : "invalid state '#{s.state}'", guess ? "set state #{guess}" : (coord_guess.present? ? "coordinates suggest #{coord_guess}" : "ask owner"))
end
blank_country = shelters.select { |s| s.country.blank? }
write("3a_invalid_state", bad_state)
bad_country = shelters.select { |s| s.country.present? && !(Country::NAMES.key?(s.country.strip.upcase) || s.country == Country::WORLDWIDE) }
  .map { |s| row(s, "invalid country '#{s.country}'", "fix code") } +
  blank_country.map { |s| row(s, "blank country", US_ALL.include?(st.(s)) ? "set US (state #{st.(s)})" : "ask owner") }
write("3b_country_invalid_or_blank", bad_country)

ZIP3 = [ [ 5, 5, "NY" ], [ 6, 7, "PR" ], [ 8, 8, "VI" ], [ 9, 9, "PR" ], [ 10, 27, "MA" ], [ 28, 29, "RI" ], [ 30, 38, "NH" ], [ 39, 49, "ME" ],
        [ 50, 54, "VT" ], [ 55, 55, "MA" ], [ 56, 59, "VT" ], [ 60, 69, "CT" ], [ 70, 89, "NJ" ], [ 100, 149, "NY" ], [ 150, 196, "PA" ],
        [ 197, 199, "DE" ], [ 200, 200, "DC" ], [ 201, 201, "VA" ], [ 202, 205, "DC" ], [ 206, 219, "MD" ], [ 220, 246, "VA" ], [ 247, 268, "WV" ],
        [ 270, 289, "NC" ], [ 290, 299, "SC" ], [ 300, 319, "GA" ], [ 398, 399, "GA" ], [ 320, 349, "FL" ], [ 350, 369, "AL" ], [ 370, 385, "TN" ],
        [ 386, 397, "MS" ], [ 400, 427, "KY" ], [ 430, 459, "OH" ], [ 460, 479, "IN" ], [ 480, 499, "MI" ], [ 500, 528, "IA" ], [ 530, 549, "WI" ],
        [ 550, 567, "MN" ], [ 569, 569, "DC" ], [ 570, 577, "SD" ], [ 580, 588, "ND" ], [ 590, 599, "MT" ], [ 600, 629, "IL" ], [ 630, 658, "MO" ],
        [ 660, 679, "KS" ], [ 680, 693, "NE" ], [ 700, 714, "LA" ], [ 716, 729, "AR" ], [ 730, 732, "OK" ], [ 733, 733, "TX" ], [ 734, 749, "OK" ],
        [ 750, 799, "TX" ], [ 885, 885, "TX" ], [ 800, 816, "CO" ], [ 820, 831, "WY" ], [ 832, 838, "ID" ], [ 840, 847, "UT" ], [ 850, 865, "AZ" ],
        [ 870, 884, "NM" ], [ 889, 898, "NV" ], [ 900, 961, "CA" ], [ 967, 968, "HI" ], [ 969, 969, "GU" ], [ 970, 979, "OR" ], [ 980, 994, "WA" ], [ 995, 999, "AK" ] ]
zip_state = ->(z) { p3 = z.to_i / 100; return "AS" if z.to_i == 96799; ZIP3.find { p3.between?(_1[0], _1[1]) }&.last }
bad_zip = shelters.select { |s| ctry.(s) == "US" && s.zip.to_i.positive? && US_ALL.include?(st.(s)) }.filter_map do |s|
  zs = zip_state.(s.zip)
  next if zs == st.(s) || (zs == "MP" && st.(s) == "GU")
  z5 = s.zip.to_s.rjust(5, "0")
  row(s, zs ? "ZIP #{z5} belongs to #{zs}, state is #{st.(s)}" : "ZIP #{z5} not a valid US prefix", zs ? "fix ZIP or state (coords say #{s.latitude ? states_at(s.latitude.to_f, s.longitude.to_f).join('/') : 'n/a'})" : "fix ZIP")
end
write("3c_zip_state_mismatch", bad_zip)

junk_name = shelters.select do |s|
  n = s.name.to_s.strip
  n.blank? || n.length < 3 || n !~ /[[:alpha:]]{2}/ || n =~ /\A(test|tbd|n\/?a|none|unknown|xxx+|asdf|delete|duplicate|do not use)\b/i || n =~ /\Azz\s*-/i || n =~ /\A[^[:alnum:]]/ || n =~ /\A00/
end.map { |s| row(s, "blank or junk name '#{s.name}'", "rename or archive") }
write("3d_junk_names", junk_name)

dups = shelters.reject { _1.name.blank? }.group_by { |s| [ s.name.to_s.downcase.gsub(/[^[:alnum:]]/, ""), s.town.to_s.strip.downcase, st.(s) ] }.select { _2.size > 1 }
dup_rows = dups.flat_map do |_, list|
  keep = list.max_by { _1.updated_at || Time.at(0) }
  list.map { |s| row(s, "duplicate of #{(list - [ s ]).map(&:id).join(' ')} (same name, city, state)", s == keep ? "keep (most recent)" : "merge into #{keep.id}") }
end
write("3e_duplicates", dup_rows)
puts "duplicate groups: #{dups.size}"

bad_web = shelters.select { _1.website.present? }.filter_map do |s|
  w = s.website.strip
  reason = if w =~ /\s/ && w !~ /\Ahttps?:\/\/\S+\z/ then "contains spaces/text"
  elsif w.include?("@") && w !~ /\Ahttps?:/ then "looks like an email"
  elsif w !~ /\./ || w =~ /\Ahttps?:\/\/(n\/a|none)/i then "no domain"
  elsif w =~ /\Ahttps?:\/\/?\z/i || w =~ /\Ahttp(s)?:[^\/]/i || w =~ /\Ahtt?p?s?\/\//i || w =~ /\Awww\.?\z/i then "broken scheme"
  elsif w.scan(/http/i).size > 1 then "wrapped or redirect link"
  elsif w =~ /\A(n\/?a|none|tbd|unknown)\z/i then "placeholder"
  end
  row(s, "website '#{w.truncate(80)}' #{reason}", "clean up website") if reason
end
write("3f_bad_websites", bad_web)

cutoff = 5.years.ago
stale = shelters.select { |s| s.read_attribute("status").to_i != 3 && (s.updated_at.nil? || s.updated_at < cutoff) }
stale_by = stale.group_by { ctry.(_1) == "US" ? (st.(_1).presence || "US-blank") : "#{ctry.(_1).presence || '??'} (non-US)" }.transform_values(&:size).sort_by { -_2 }
CSV.open(File.join(OUT, "3g_stale_open_by_state.csv"), "w") { |c| c << %w[state_or_country open_not_updated_5y]; stale_by.each { c << _1 } }
puts "stale open 5y: #{stale.size}; by status #{stale.map { _1.read_attribute("status") }.tally}"; p stale_by.first(12)

no_place = with_coords.select { |s| s.town.blank? || (ctry.(s) == "US" && st.(s).blank?) || s.country.blank? }.map do |s|
  sugg = states_at(s.latitude.to_f, s.longitude.to_f)
  sugg = countries_at(s.latitude.to_f, s.longitude.to_f) if sugg.empty?
  row(s, "has coordinates but missing #{[ ('city' if s.town.blank?), ('state' if ctry.(s) == 'US' && st.(s).blank?), ('country' if s.country.blank?) ].compact.join(', ')}", "coordinates suggest #{sugg.join('/').presence || 'unknown'}; reverse-geocode or ask owner")
end
write("3h_coords_without_place", no_place)
puts "no_place breakdown: #{no_place.map { _1[11] }.tally}"

# Refine fixes in check 1: when ZIP and coordinates agree on another state, the state field is what is wrong.
by_id = shelters.index_by(&:id)
refined = $wrong.map do |r|
  r = r[0..-2]
  s = by_id[r[0]]
  m = r[11].match(/in_other_state ([A-Z\/]+)/)
  if m && s.zip.to_i.positive? && (zs = zip_state.(s.zip)) && m[1].split("/").include?(zs)
    r[11] = r[11].sub("in_other_state", "state_field_wrong (ZIP and coordinates agree) in_other_state")
    r[12] = "change state #{st.(s)} -> #{zs}; keep coordinates"
  elsif m && s.town.present? && !s.town.to_s.match?(/\A(all|various|statewide|n\/?a)\z/i)
    r[11] = r[11].sub("in_other_state", "same_city_name_other_state?")
  elsif m
    r[11] = r[11].sub("in_other_state", "no_or_junk_city_matched_elsewhere")
  end
  r
end
write("1_outside_state_or_country", refined)
p refined.map { _1[11].split(/[ ;]/).first }.tally
