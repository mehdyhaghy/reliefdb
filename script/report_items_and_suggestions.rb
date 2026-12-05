# Read-only report: item names that look duplicated or broken, and recent suggestions (to see spam).
# On prod:
#   ssh -i "$SSH_KEY" "$HOST" "cd /opt/reliefdb && docker compose --env-file .env.production \
#     -f deploy/docker-compose.prod.yml exec -T web bin/rails runner -" < script/report_items_and_suggestions.rb
live = Item.where(trashed_at: nil, archived_at: nil)
used = Condition.group(:item_id).count
puts "== items: #{Item.count} total, #{live.count} live (not archived or trashed), #{live.where(id: used.keys).count} live and used"

rows = live.pluck(:id, :name)
key = ->(name) { name.to_s.unicode_normalize(:nfkc).downcase.gsub(/[^[:alnum:]]+/, " ").strip.squeeze(" ") }
show = ->(id, name) { "##{id} #{name.inspect} (#{used[id] || 0} uses)" }

puts "\n== same name except case, spaces or punctuation"
groups = rows.group_by { |_, name| key.call(name) }.select { |_, list| list.size > 1 }
groups.sort_by { |k, _| k }.each { |_, list| puts "  " + list.map { |id, name| show.call(id, name) }.join("  |  ") }
puts "  (#{groups.size} groups)"

puts "\n== singular/plural pairs"
singular = ->(k) { k.sub(/ies\z/, "y").sub(/(ch|sh|x|s)es\z/, '\1').sub(/s\z/, "") }
plural = rows.group_by { |_, name| singular.call(key.call(name)) }.select { |_, list| list.map { |_, n| key.call(n) }.uniq.size > 1 }
plural.sort_by { |k, _| k }.each { |_, list| puts "  " + list.map { |id, name| show.call(id, name) }.join("  |  ") }
puts "  (#{plural.size} groups)"

puts "\n== suspicious names"
checks = {
  "blank" => ->(n) { n.to_s.strip.empty? },
  "leading/trailing or double spaces" => ->(n) { n != n.to_s.strip || n.include?("  ") },
  "HTML or character codes" => ->(n) { n.match?(/<[a-z\/]|&[a-z#0-9]+;/i) },
  "replacement or control characters" => ->(n) { n.match?(/[�\u0000-\u001F\u007F]/) },
  "mojibake (Ã, â€)" => ->(n) { n.match?(/Ã.|â€/) },
  "only digits or punctuation" => ->(n) { n.strip.match?(/\A[^[:alpha:]]+\z/) },
  "very short (< 3 letters)" => ->(n) { n.strip.length.between?(1, 2) },
  "very long (> 80 chars)" => ->(n) { n.length > 80 },
  "looks like a test" => ->(n) { n.match?(/\b(test|asdf|xxx|foo|dummy)\b/i) }
}
checks.each do |label, check|
  hits = rows.select { |_, name| check.call(name.to_s) }
  next if hits.empty?
  puts "  #{label}: #{hits.size}"
  hits.first(25).each { |id, name| puts "    #{show.call(id, name)}" }
end

puts "\n== live items no one uses: #{live.where.not(id: used.keys).count}"

puts "\n== suggestions per day, last 14 days (kind, status)"
OrgSuggestion.where(created_at: 14.days.ago..).group("created_at::date", :kind, :status).order("created_at::date").count
  .each { |(day, kind, status), n| puts "  #{day} #{kind} #{status}: #{n}" }

puts "\n== last 15 suggestions"
OrgSuggestion.order(created_at: :desc).limit(15).each do |s|
  text = [ s.name, s.website, s.details ].compact.join(" / ").squish.first(110)
  contact_domain = s.contact.to_s[/@(.+)\z/, 1]
  puts "  #{s.created_at.utc.strftime('%m-%d %H:%M')} #{s.kind} #{s.status} contact@#{contact_domain.inspect}: #{text}"
end
