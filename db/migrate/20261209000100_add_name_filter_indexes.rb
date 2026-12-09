# Grid filters compare LOWER(CAST(name AS TEXT)); without these, every filtered list read the
# whole items and shelters tables. The btree serves "equals", the trigram index "contains".
class AddNameFilterIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :items, "lower((name)::text)", name: "index_items_on_lower_name", algorithm: :concurrently, if_not_exists: true
    add_index :items, "lower((name)::text) gin_trgm_ops", using: :gin, name: "index_items_on_lower_name_trgm", algorithm: :concurrently, if_not_exists: true
    add_index :shelters, "lower((name)::text) gin_trgm_ops", using: :gin, name: "index_shelters_on_lower_name_trgm", algorithm: :concurrently, if_not_exists: true
  end
end
