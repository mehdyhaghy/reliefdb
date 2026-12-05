class CreateFacilityTypeColors < ActiveRecord::Migration[8.1]
  def change
    create_table :facility_type_colors do |t|
      t.integer :facility_type, null: false
      t.string :color, null: false, limit: 7
      t.timestamps
    end
    add_index :facility_type_colors, :facility_type, unique: true
  end
end
