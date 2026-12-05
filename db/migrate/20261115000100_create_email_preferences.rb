# Email preferences: a user's choice per email type (announcements, later others) and a switch
# that turns off every email except account mail (sign-up, password reset, deletion notice).
class CreateEmailPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :emails_off_at, :datetime
    create_table :email_preferences do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, limit: 40, null: false
      t.boolean :subscribed, null: false
      t.timestamps
      t.index [ :user_id, :kind ], unique: true
    end
  end
end
