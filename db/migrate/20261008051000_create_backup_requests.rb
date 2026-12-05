class CreateBackupRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :backup_requests do |t|
      t.string :kind, null: false
      t.string :status, null: false, default: "queued"
      t.references :requested_by, foreign_key: false, index: false
      t.datetime :requested_at, null: false
      t.datetime :started_at
      t.datetime :finished_at
      t.string :filename
      t.text :error
    end
    add_index :backup_requests, [ :status, :requested_at ]
  end
end
