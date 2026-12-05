# An email the facility publishes itself, shown to everyone (bug bash 261011-109).
class AddPublicEmailToShelters < ActiveRecord::Migration[8.1]
  def change
    add_column :shelters, :public_email, :string
  end
end
