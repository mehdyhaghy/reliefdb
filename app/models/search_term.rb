# Aggregated search terms for the admin activity dashboard. Only the normalized
# term and a count are stored; nothing identifies who searched.
class SearchTerm < ApplicationRecord
  SOURCES = %w[facilities map map_place api_facilities api_availability mcp_facilities mcp_availability].freeze

  def self.track(source, term)
    term = term.to_s.squish.downcase.first(100)
    return if term.length < 2 || SOURCES.exclude?(source)
    upsert({ source: source, term: term, searches_count: 1, last_searched_at: Time.current },
           unique_by: [ :source, :term ],
           on_duplicate: Arel.sql("searches_count = search_terms.searches_count + 1, last_searched_at = EXCLUDED.last_searched_at"))
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("Search term not recorded: #{e.message}")
  end
end
