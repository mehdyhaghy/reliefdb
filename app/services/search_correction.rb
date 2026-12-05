# Typo-tolerant search: when nothing matches a search ("Bostn", "Nepall"), each unknown word is
# replaced by the closest word used in facility names, organizations, cities, items, country, continent or US state
# names (PostgreSQL pg_trgm similarity; ties go to the more common word). Searches that already match are left alone.
module SearchCorrection
  MIN_SIMILARITY = 0.4
  MAX_WORDS = 6

  # The term to search for: the term itself when it matches something, else its correction.
  # Returns [term, corrected?].
  def self.resolve(term)
    term = term.to_s.strip
    return [ term, false ] if term.size < 3 || matches?(term)
    corrected = correct(term)
    corrected && corrected != term.downcase && matches?(corrected) ? [ corrected, true ] : [ term, false ]
  end

  def self.matches?(term)
    Shelter.where(*FacilityTextSearch.condition(term)).exists? ||
      Item.where(archived_at: nil).where("items.name ILIKE ?", "%#{Shelter.sanitize_sql_like(term)}%").exists?
  end

  def self.correct(term)
    Rails.cache.fetch([ "search-correction/v1", term.downcase ], expires_in: 1.hour) do
      words = term.downcase.split(/[^[:alnum:]]+/).reject(&:blank?).first(MAX_WORDS)
      words.map { |word| word.size < 4 || word.match?(/\d/) ? word : closest(word) || word }.join(" ")
    end
  end

  def self.closest(word)
    sql = <<~'SQL'.squish
      WITH vocabulary AS (
        SELECT word, COUNT(*) AS uses FROM (
          SELECT regexp_split_to_table(LOWER(CONCAT_WS(' ', name, organization, town)), '\W+') AS word FROM shelters
          UNION ALL SELECT regexp_split_to_table(LOWER(name), '\W+') FROM items WHERE archived_at IS NULL
          UNION ALL SELECT regexp_split_to_table(LOWER(country_name), '\W+') FROM unnest(ARRAY[:countries]::text[]) AS country_name
        ) words WHERE LENGTH(word) >= 3 AND word !~ '\d' GROUP BY word
      )
      SELECT word FROM vocabulary WHERE similarity(word, :word) >= :min
      ORDER BY similarity(word, :word) DESC, uses DESC, word LIMIT 1
    SQL
    Shelter.connection.select_value(Shelter.sanitize_sql([ sql, { word:, min: MIN_SIMILARITY, countries: Country::NAMES.values + Country::US_STATE_NAMES.values + Country::CONTINENTS.keys } ]))
  end
end
