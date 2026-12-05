# Per-request context (the signed-in user; the MCP calls in this request), reset automatically after each request.
class Current < ActiveSupport::CurrentAttributes
  attribute :user
  attribute :mcp_calls
end
