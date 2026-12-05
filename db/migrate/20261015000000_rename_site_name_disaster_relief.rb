# The header brand reads "Disaster Relief Database" (bug bash 261011-114); custom names are kept.
class RenameSiteNameDisasterRelief < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE site_settings SET site_name = 'Disaster Relief Database' WHERE site_name = 'Relief Database'"
    Rails.cache.delete(SiteSetting::CACHE_KEY)
  end

  def down
    execute "UPDATE site_settings SET site_name = 'Relief Database' WHERE site_name = 'Disaster Relief Database'"
    Rails.cache.delete(SiteSetting::CACHE_KEY)
  end
end
