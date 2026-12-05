# Header brand line in Spanish, shown when the interface is in Spanish.
class AddSpanishSiteTagline < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :site_tagline_es, :string
  end
end
