require "test_helper"

# Public MCP server at /mcp: the same read-only searches as the JSON API, with limits and counts.
class McpTest < ActionDispatch::IntegrationTest
  HEADERS = { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json, text/event-stream",
              "MCP-Protocol-Version" => "2025-11-25", "User-Agent" => "Test-Agent/1.0" }.freeze

  setup do
    @shelter = Shelter.order(:id).first
    @shelter.update_columns(latitude: 30.27, longitude: -97.74, status: 1, facility_type: 1, town: "Austin", state: "TX", country: "US")
    @water = Item.create!(name: "Zebrawater, Bottled (MCP test)")
    Surplus.create!(shelter: @shelter, item: @water, surplus_individual: 12)
  end

  def rpc(method, params = nil, id: 1)
    post "/mcp", params: { jsonrpc: "2.0", id: id, method: method, params: params }.compact.to_json, headers: HEADERS
    response.parsed_body
  end

  def call_tool(name, arguments) = rpc("tools/call", { name: name, arguments: arguments })

  test "lists the three read-only tools and only the tools capability" do
    init = rpc("initialize", { protocolVersion: "2025-11-25", capabilities: {}, clientInfo: { name: "test", version: "1" } })
    assert_equal({ "tools" => {} }, init.dig("result", "capabilities"))
    tools = rpc("tools/list").dig("result", "tools")
    assert_equal %w[search_relief_facilities search_available_supplies get_facility_details], tools.map { |tool| tool["name"] }
    assert tools.all? { |tool| tool.dig("annotations", "readOnlyHint") && !tool.dig("annotations", "destructiveHint") }
  end

  test "a search returns what the public API returns, and is counted without the caller's address" do
    result = call_tool("search_available_supplies", { need: "zebrawater", lat: 30.27, lng: -97.74 })["result"]
    assert_not result["isError"]
    assert_equal @shelter.id, result.dig("structuredContent", "results", 0, "facility", "id")
    assert_includes result.dig("content", 0, "text"), "Zebrawater"
    call = AgentCall.find_by!(channel: "mcp", tool: "search_available_supplies")
    assert_equal [ 1, 0, "test-agent" ], [ call.calls, call.errors_count, call.client ]
    assert_equal 1, SearchTerm.where(source: "mcp_availability", term: "zebrawater").count
  end

  test "facility details by id, and an error result for an unknown id" do
    assert_equal @shelter.name, call_tool("get_facility_details", { id: @shelter.id }).dig("result", "structuredContent", "result", "name")
    assert call_tool("get_facility_details", { id: 999_999_999 }).dig("result", "isError")
  end

  test "oversized or unexpected arguments are refused" do
    assert call_tool("search_relief_facilities", { query: "x" * 500 }).dig("result", "isError")
    assert call_tool("search_relief_facilities", { query: "water", sql: "drop" }).dig("result", "isError")
    post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/list", params: { pad: "x" * 20_000 } }.to_json, headers: HEADERS
    assert_response :content_too_large
  end

  test "too many calls get a JSON-RPC error with Retry-After, counted as refused" do
    store = McpController.cache_store
    store.define_singleton_method(:increment) { |*| McpController::PER_MINUTE + 1 }
    post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: HEADERS
    store.singleton_class.remove_method(:increment)
    assert_response :too_many_requests
    assert_equal "60", response.headers["Retry-After"]
    assert_equal(-32_000, response.parsed_body.dig("error", "code"))
    assert AgentCall.exists?(channel: "mcp", tool: AgentCall::RATE_LIMITED)
  end

  test "typed places are limited per address; coordinates are not" do
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    AgentLimits::PLACE_LOOKUPS_PER_ADDRESS.times { call_tool("search_relief_facilities", { near: "Austin, TX" }) }
    assert_match "Too many place lookups", call_tool("search_relief_facilities", { near: "Austin, TX" }).dig("result", "content", 0, "text")
    assert_not call_tool("search_relief_facilities", { lat: 30.27, lng: -97.74 }).dig("result", "isError")
  ensure
    Rails.cache = original
  end

  test "admins can turn the endpoint off" do
    SiteSetting.instance.update!(mcp_enabled: false)
    rpc("tools/list")
    assert_response :not_found
  end

  test "no session cookie or CSRF token is needed" do
    rpc("tools/list")
    assert_response :success
    assert_nil response.headers["Mcp-Session-Id"]
  end
end
