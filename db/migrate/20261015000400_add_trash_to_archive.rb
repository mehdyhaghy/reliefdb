# Archived facilities and items can be moved to the trash, which deletes them for good
# after 30 days (TrashPurgeJob).
class AddTrashToArchive < ActiveRecord::Migration[8.1]
  def change
    %i[shelters items].each do |table|
      add_column table, :trashed_at, :datetime
      add_column table, :trashed_by_id, :integer
      add_index table, :trashed_at
    end
  end
end
