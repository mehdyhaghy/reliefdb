# The website and email themes admins pick in Site settings (see app/assets/tailwind/themes.css).
class AddThemesToSiteSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :theme, :string, null: false, default: "relief"
    add_column :site_settings, :email_theme, :string, null: false, default: "relief"
  end
end
