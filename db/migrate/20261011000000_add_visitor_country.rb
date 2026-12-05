# Country for each user's profile, and IP ranges to guess an anonymous visitor's country
# (loaded by `bin/rails ip_country:update` from a public-domain database).
class AddVisitorCountry < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :country, :string, limit: 3

    create_table :ip_country_ranges do |t|
      t.inet :start_ip, null: false
      t.inet :end_ip, null: false
      t.string :country, limit: 2, null: false
    end
    add_index :ip_country_ranges, :start_ip
  end
end
