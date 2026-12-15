# The map's facility points are cached by the newest update among facilities that are not archived.
# Every map request asked for it by reading all facilities (8 ms, 214,904 times: the most database
# time of any query, 2026-12-15); with this index it reads one entry.
class AddSheltersLiveUpdatedAtIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :shelters, :updated_at, where: "archived_at IS NULL", name: "index_shelters_on_updated_at_live",
              algorithm: :concurrently, if_not_exists: true
  end
end
