# "Shelter Supplies" leaves the home page buttons (bug bash 261011-101); other saved links are kept.
class DropShelterSuppliesQuickLink < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE site_settings
      SET quick_links = regexp_replace(quick_links, '^[^\\n|]*\\|\\s*Shelter Supplies\\s*(\\n|$)', '', 'gn')
      WHERE quick_links ~ '\\|\\s*Shelter Supplies'
    SQL
  end

  def down; end
end
