# The visitor's software (ClientFingerprint): its JA4 when it reached the server directly, a hash
# of its browser headers when it came through Cloudflare. Admin › Visitor stats groups by it.
class AddClientToStatVisits < ActiveRecord::Migration[8.1]
  def change
    add_column :stat_visits, :client, :string, limit: 40
  end
end
