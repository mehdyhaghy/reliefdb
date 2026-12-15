# Admin › Visitor stats "active now" counts visits that ended in the last 30 minutes; without this
# index it read every visit (2.1 million rows, up to 5 s, 2026-12-15).
class AddStatVisitsEndedAtIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :stat_visits, :ended_at, algorithm: :concurrently, if_not_exists: true
  end
end
