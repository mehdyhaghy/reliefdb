# Header brand line in French, shown when the interface is in French.
class AddFrenchSiteTagline < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :site_tagline_fr, :string
  end
end
