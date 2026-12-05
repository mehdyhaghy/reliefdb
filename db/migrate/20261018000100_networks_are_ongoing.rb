# Networks are never active or archived, only on-going: a network lasts until its groups stop
# working together, and then they are taken out of it (bug bash 261018-004).
class NetworksAreOngoing < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE campaigns SET status = 'ongoing' WHERE network AND status <> 'ongoing'"
  end

  # The earlier active/archived split is not kept; going down leaves them on-going.
  def down; end
end
