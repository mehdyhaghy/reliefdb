# Trigram indexes for the two "contains" searches that still read whole tables:
# - items.name ILIKE '%…%' (map item search, ANY/ALL item expansion);
# - the facility text search over name, organization and city (FacilityTextSearch::TEXT_SQL).
#   CONCAT_WS cannot be indexed (it is not immutable), so the search uses the same text joined
#   with || instead; a search word never holds a space, so it matches the same facilities.
class AddSearchTrigramIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :items, "name gin_trgm_ops", using: :gin, name: "index_items_on_name_trgm", algorithm: :concurrently, if_not_exists: true
    add_index :shelters, "lower(COALESCE(name, '') || ' ' || COALESCE(organization, '') || ' ' || COALESCE(town, '')) gin_trgm_ops",
              using: :gin, name: "index_shelters_on_search_text_trgm", algorithm: :concurrently, if_not_exists: true
  end
end
