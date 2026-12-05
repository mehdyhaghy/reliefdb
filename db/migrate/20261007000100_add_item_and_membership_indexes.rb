class AddItemAndMembershipIndexes < ActiveRecord::Migration[8.1]
  def change
    # Item/category filters and need/availability matches look conditions up by item.
    add_index :conditions, [ :item_id, :type ], if_not_exists: true
    # Facility owners are looked up by facility.
    add_index :shelters_users, [ :shelter_id, :user_id ], if_not_exists: true
  end
end
