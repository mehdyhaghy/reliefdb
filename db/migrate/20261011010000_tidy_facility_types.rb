# "Unassigned Region/Area" is retired: its one record is a business. "destination not
# assigned yet" is a placeholder, so it goes to the archive.
class TidyFacilityTypes < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE shelters SET facility_type = 11 WHERE id = 254 AND facility_type = 5 AND name ILIKE 'Horizon Transport%'"
    execute "UPDATE shelters SET archived_at = CURRENT_TIMESTAMP WHERE archived_at IS NULL AND TRIM(LOWER(name)) = 'destination not assigned yet'"
  end

  def down
    execute "UPDATE shelters SET facility_type = 5 WHERE id = 254 AND facility_type = 11 AND name ILIKE 'Horizon Transport%'"
  end
end
