class AddHighlightedToFaqEntries < ActiveRecord::Migration[8.1]
  def change
    # A question that stands out on the FAQ page (bug bash 261020-005).
    add_column :faq_entries, :highlighted, :boolean, default: false, null: false
  end
end
