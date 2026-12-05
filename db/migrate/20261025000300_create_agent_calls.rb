# Daily counts of calls to the public API and MCP endpoint, per tool and client, for Admin › Activity.
# No address or other detail about who called is kept.
class CreateAgentCalls < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_calls do |t|
      t.date :day, null: false
      t.string :channel, limit: 8, null: false
      t.string :tool, limit: 40, null: false
      t.string :client, limit: 40, null: false
      t.integer :calls, null: false, default: 0
      t.integer :errors_count, null: false, default: 0
      t.bigint :total_ms, null: false, default: 0
    end
    add_index :agent_calls, [ :day, :channel, :tool, :client ], unique: true
  end
end
