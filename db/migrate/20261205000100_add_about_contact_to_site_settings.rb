# The About page's sign-off name and phone come from site settings, not the code.
class AddAboutContactToSiteSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :about_contact_name, :string
    add_column :site_settings, :about_contact_phone, :string
  end
end
