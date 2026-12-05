class PrivNewShelters < ActiveRecord::Migration[7.0]
  def self.up
    add_column :users, :priv_new_shelters, :boolean
  end

  def self.down
    remove :users, :priv_new_shelters
  end
end
