# Text search over facilities: every word of the search must appear, in any order, in the name,
# organization, city or country, whole or as part of a word ("africa" finds "African"; "central
# african republic" finds a facility in that country) (bug bash 261123-003). "africa", "asia" or
# "europe" finds the countries on that continent ("africa" finds Kenya, bug bash 261124-002). A word may also be the
# start of a word in a US state name ("mississippi" finds state MS, bug bash 261201-001), and the
# whole search may be a state code. Spelling stays exact: close spellings are a separate choice (bug bash 261019-001).
module FacilityTextSearch
  MAX_WORDS = 8
  # Joined with || rather than CONCAT_WS so index_shelters_on_search_text_trgm serves it (a search
  # word never holds a space, so the extra spaces left by a blank field change nothing).
  TEXT_SQL = "LOWER(COALESCE(shelters.name, '') || ' ' || COALESCE(shelters.organization, '') || ' ' || COALESCE(shelters.town, '')) LIKE ?".freeze
  ITEM_SQL = "EXISTS (SELECT 1 FROM conditions JOIN items ON items.id = conditions.item_id " \
             "WHERE conditions.shelter_id = shelters.id AND items.archived_at IS NULL AND LOWER(items.name) LIKE ?".freeze

  # Words too common to pick out a state ("united", "islands", "american").
  STATE_SKIP_WORDS = %w[of united states islands american district].freeze
  STATE_WORDS = Country::US_STATE_NAMES.flat_map { |code, name|
    (name.downcase.split - STATE_SKIP_WORDS).map { |word| [ word, code ] }
  }.freeze

  def self.words(term) = term.to_s.downcase.split(/[^[:alnum:]]+/).compact_blank.uniq.first(MAX_WORDS)

  # [sql, *values]: a WHERE condition on shelters with ? placeholders, for where(*condition) or
  # a list's own condition array. items: nil (facility fields only), :public or :all (also the
  # names of the items a facility lists; :public leaves out internal-use-only items).
  def self.condition(term, items: nil)
    term = term.to_s.strip
    clauses, values = [], []
    words(term).each do |word|
      like = "%#{Shelter.sanitize_sql_like(word)}%"
      parts = [ TEXT_SQL ]
      values << like
      if (codes = Country.codes_named(word, match: "contains") | Country.codes_on_continent(word)).any?
        parts << "UPPER(shelters.country) IN (?)"
        values << codes
      end
      if (states = state_codes(word)).any?
        parts << "UPPER(TRIM(shelters.state)) IN (?)"
        values << states
      end
      if items
        parts << ITEM_SQL + (items == :public ? " AND items.id NOT IN (#{Item::INTERNAL_ONLY_IDS_SQL}))" : ")")
        values << like
      end
      clauses << "(#{parts.join(" OR ")})"
    end
    state = "UPPER(TRIM(shelters.state)) = UPPER(?)"
    [ clauses.any? ? "((#{clauses.join(" AND ")}) OR #{state})" : "(#{state})", *values, term ]
  end

  def self.state_codes(word)
    return [] if word.size < 3
    STATE_WORDS.filter_map { |name_word, code| code if name_word.start_with?(word) }.uniq
  end
end
