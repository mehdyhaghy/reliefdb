# The Quick start page text, edited by admins. Saved in the database because the
# app directory is read-only in the container.
class AddQuickStartToSiteSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :quick_start, :text
  end
end
