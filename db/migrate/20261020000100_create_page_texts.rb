# Page sections admins rewrite in the site's editor (Help › Entering facilities, the list guides),
# one row per section and language (bug bash 261019-004).
class CreatePageTexts < ActiveRecord::Migration[8.1]
  def change
    create_table :page_texts do |t|
      t.string :key, null: false
      t.string :locale, null: false, limit: 8
      t.text :body, null: false
      t.integer :updated_by_id
      t.timestamps
    end
    add_index :page_texts, %i[key locale], unique: true
  end
end
