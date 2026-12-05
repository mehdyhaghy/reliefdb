# Organizations the public suggests from the Contact page (bug bash 261011-74); admins review them.
class CreateOrgSuggestions < ActiveRecord::Migration[8.1]
  def change
    create_table :org_suggestions do |t|
      t.string :name, null: false
      t.string :place
      t.string :website
      t.text :details
      t.string :contact
      t.string :status, null: false, default: "new"
      t.timestamps
    end
    add_index :org_suggestions, [ :status, :created_at ]
  end
end
