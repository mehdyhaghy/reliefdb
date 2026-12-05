# The browser's preferred language for Admin › Visitor stats, to see whether another interface
# language is wanted.
class AddLanguageToStatVisits < ActiveRecord::Migration[8.1]
  def change
    add_column :stat_visits, :language, :string, limit: 8
  end
end
