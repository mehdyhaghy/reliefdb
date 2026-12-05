# Facility types get an admin-chosen icon next to their color; either one can be left at its default.
class AddIconToFacilityTypeColors < ActiveRecord::Migration[8.1]
  def change
    add_column :facility_type_colors, :icon, :string, limit: 40
    change_column_null :facility_type_colors, :color, true
  end
end
