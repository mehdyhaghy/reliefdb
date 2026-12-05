# Header brand line in Brazilian Portuguese, shown when the interface is in Portuguese.
class AddPortugueseSiteTagline < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :site_tagline_pt, :string
  end
end
