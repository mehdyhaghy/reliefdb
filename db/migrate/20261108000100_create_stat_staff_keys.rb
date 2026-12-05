# Daily visitor keys of signed-in admins' and editors' browsers, so Visitor stats can mark their
# visits as staff without a cookie (bug bash 261108-001).
class CreateStatStaffKeys < ActiveRecord::Migration[8.1]
  def change
    create_table :stat_staff_keys do |t|
      t.string :visitor_key, limit: 32, null: false
      t.datetime :created_at, null: false
      t.index :visitor_key, unique: true
    end
  end
end
