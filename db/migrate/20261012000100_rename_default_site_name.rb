# The header brand reads "Relief Database" (tester feedback); custom names are kept.
class RenameDefaultSiteName < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE site_settings SET site_name = 'Relief Database' WHERE site_name = 'Relief'"
  end

  def down
    execute "UPDATE site_settings SET site_name = 'Relief' WHERE site_name = 'Relief Database'"
  end
end
