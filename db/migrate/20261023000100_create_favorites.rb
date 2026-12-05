class CreateFavorites < ActiveRecord::Migration[8.1]
  def change
    # Facilities and networks a signed-in user starred (bug bash 261019-005).
    create_table :favorites do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :favoritable, polymorphic: true, null: false
      t.timestamps
    end
    add_index :favorites, %i[user_id favoritable_type favoritable_id], unique: true
  end
end
