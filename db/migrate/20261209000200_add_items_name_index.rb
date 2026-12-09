# The Availability/Needs list looks its item up by exact name on every filtered page.
class AddItemsNameIndex < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :items, :name, algorithm: :concurrently, if_not_exists: true
  end
end
