# Visitor statistics read from Pingap's access log (VisitorLogIngest): visits grouped from
# page views, no IP addresses or user agents stored.
class CreateVisitorStats < ActiveRecord::Migration[8.1]
  def change
    create_table :stat_visits do |t|
      # Hash of the address and browser with a salt that changes daily: a visitor is counted
      # once a day, and can not be followed from one day to the next.
      t.string :visitor_key, limit: 32, null: false
      t.datetime :started_at, null: false
      t.datetime :ended_at, null: false
      t.integer :pageviews, null: false, default: 0
      t.string :entry_path, limit: 500
      t.string :exit_path, limit: 500
      t.string :referrer_host, limit: 255
      t.string :country, limit: 2
      t.string :browser, limit: 40
      t.string :os, limit: 40
      t.string :device, limit: 20
    end
    add_index :stat_visits, :started_at
    add_index :stat_visits, [ :visitor_key, :ended_at ]

    create_table :stat_pageviews do |t|
      t.references :stat_visit, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :occurred_at, null: false
      t.string :path, limit: 500, null: false
    end
    add_index :stat_pageviews, :occurred_at

    # How far each access log file has been read.
    create_table :stat_log_cursors do |t|
      t.string :file_name, null: false
      t.bigint :position, null: false, default: 0
      t.timestamps
    end
    add_index :stat_log_cursors, :file_name, unique: true
  end
end
