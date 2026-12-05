class AddGeocodeStatusToShelters < ActiveRecord::Migration[8.1]
  def change
    # "pending" while the background map lookup runs, "failed" when the lookup service did not
    # answer, "not_found" when it found no place; blank once placed (bug bash 261019-009).
    add_column :shelters, :geocode_status, :string
  end
end
