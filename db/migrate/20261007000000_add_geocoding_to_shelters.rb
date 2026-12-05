class AddGeocodingToShelters < ActiveRecord::Migration[8.1]
  def change
    add_column :shelters, :geocoded_at, :datetime
    add_column :shelters, :geocode_source, :string
    add_column :shelters, :geocode_precision, :string
    add_index :shelters, [ :latitude, :longitude ]
  end
end
