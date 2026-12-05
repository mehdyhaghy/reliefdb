# Campaigns get a third kind, networks (groups of organizations such as co-ops or mutual aid,
# from the legacy "Affiliation:" items), and can be limited to editors (communities that could
# be targeted are not listed publicly until someone decides to).
class AddNetworkAndEditorsOnlyToCampaigns < ActiveRecord::Migration[8.1]
  def change
    add_column :campaigns, :network, :boolean, null: false, default: false
    add_column :campaigns, :editors_only, :boolean, null: false, default: false
  end
end
