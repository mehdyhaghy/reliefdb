# The Contact page also takes general feedback, kept with organization suggestions so admins
# have one inbox (Admin › Suggestions). Feedback has no organization name.
class AddKindToOrgSuggestions < ActiveRecord::Migration[8.1]
  def change
    add_column :org_suggestions, :kind, :string, null: false, default: "organization"
    change_column_null :org_suggestions, :name, true
    add_index :org_suggestions, [ :kind, :status, :created_at ]
  end
end
