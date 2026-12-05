# Announcement emails from admins: the message, who it goes to, and one row per recipient so a
# send survives restarts and never reaches anyone twice. email_daily_limit keeps the shared free
# Mailjet plan (200 a day) open for account emails.
class CreateAnnouncements < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :email_daily_limit, :integer, null: false, default: 150

    create_table :announcements do |t|
      t.string :subject, limit: 200, null: false
      t.text :body_html, null: false, default: ""
      t.string :status, limit: 20, null: false, default: "draft"
      t.jsonb :audience, null: false, default: {}
      t.datetime :scheduled_at
      t.datetime :started_at
      t.datetime :finished_at
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :sent_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
      t.index :status
    end

    create_table :announcement_recipients do |t|
      t.references :announcement, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :email, null: false
      t.string :status, limit: 20, null: false, default: "pending"
      t.datetime :sent_at
      t.integer :attempts, null: false, default: 0
      t.string :error, limit: 300
      t.index [ :announcement_id, :user_id ], unique: true
      t.index [ :announcement_id, :status ]
      t.index :sent_at
    end
  end
end
