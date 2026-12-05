# The Projects/Tasks feature was never used (0 rows in production on 2026-10-14) and is removed.
class DropProjectsAndTasks < ActiveRecord::Migration[8.1]
  def up
    %w[tasks projects].each do |table|
      count = select_value("SELECT COUNT(*) FROM #{table}").to_i
      raise "#{table} has #{count} rows; export them before dropping" if count.positive?
    end
    drop_table :tasks
    drop_table :projects
  end

  def down
    create_table :projects do |t|
      t.datetime :created_on
      t.integer :lock_version, default: 0
      t.string :project_name
      t.text :project_notes
      t.integer :shelter_id, index: true
      t.datetime :updated_on
    end
    create_table :tasks do |t|
      t.datetime :created_on
      t.boolean :done, default: false
      t.integer :lock_version, default: 0
      t.integer :position, default: 0
      t.integer :project_id
      t.string :task_name
      t.datetime :updated_on
      t.index [ :project_id, :position ]
    end
  end
end
