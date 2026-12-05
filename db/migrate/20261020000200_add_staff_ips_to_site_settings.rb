# Addresses whose visits count as staff in Admin › Visitor stats, such as the office or a tester's
# home connection; kept in the database, not in the code.
class AddStaffIpsToSiteSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :staff_ips, :text
  end
end
