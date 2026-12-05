# Visits from admins' and editors' browsers, so Admin › Visitor stats can leave them out on request.
class AddStaffToStatVisits < ActiveRecord::Migration[8.1]
  def change
    add_column :stat_visits, :staff, :boolean, null: false, default: false
  end
end
