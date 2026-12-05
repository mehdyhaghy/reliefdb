class CreateSearchTerms < ActiveRecord::Migration[8.1]
  def change
    # Aggregate counts of what people search for (no IPs or user ids).
    create_table :search_terms do |t|
      t.string :source, null: false
      t.string :term, null: false
      t.integer :searches_count, null: false, default: 0
      t.datetime :last_searched_at, null: false
    end
    add_index :search_terms, [ :source, :term ], unique: true
    add_index :search_terms, :last_searched_at
  end
end
