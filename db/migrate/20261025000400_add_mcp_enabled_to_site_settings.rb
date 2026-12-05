# Lets admins turn the public MCP endpoint (/mcp) off without a deploy.
class AddMcpEnabledToSiteSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :site_settings, :mcp_enabled, :boolean, null: false, default: true
  end
end
