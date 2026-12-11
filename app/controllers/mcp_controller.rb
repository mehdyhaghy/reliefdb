# Public MCP endpoint (POST /mcp, Streamable HTTP, stateless): the read-only searches of ReliefMcp
# for agents. No sign-in. Limits, cheapest first:
#   Pingap: own location with a small body size, per-address rate and concurrency caps (deploy/pingap).
#   Here:   per address per minute and per day, and a cap for everyone together, so many addresses
#           can't overload the database; typed places are limited further (AgentLimits).
#   Admin › Settings can turn the endpoint off.
# Each call is counted per day, tool and client in Admin › Activity and logged as one line; the
# caller's address is used for the limits only and never stored.
class McpController < ApplicationController
  skip_before_action :login_required
  # Agents calling tools have their own limits here (AgentLimits and the proxy's mcp location).
  skip_before_action :limit_crawler
  skip_forgery_protection
  around_action { |_, action| I18n.with_locale(:en, &action) }
  before_action { head :not_found unless helpers.site_settings.mcp_enabled }

  PER_MINUTE = 30
  PER_DAY = 1_000
  EVERYONE_PER_MINUTE = 600
  MAX_REQUEST_BYTES = 16.kilobytes

  TOO_MANY = lambda do
    AgentCall.record(channel: "mcp", tool: AgentCall::RATE_LIMITED, client: AgentCall.client_from(request.user_agent), error: true)
    response.headers["Retry-After"] = "60"
    render json: { jsonrpc: "2.0", id: nil, error: { code: -32_000, message: "Too many requests; wait a minute and try again." } },
           status: :too_many_requests
  end
  rate_limit to: PER_MINUTE, within: 1.minute, name: "minute", with: TOO_MANY
  rate_limit to: PER_DAY, within: 1.day, name: "day", with: TOO_MANY
  rate_limit to: EVERYONE_PER_MINUTE, within: 1.minute, name: "everyone", by: -> { "all" }, with: TOO_MANY

  def handle
    Current.mcp_calls = []
    status, headers, body = transport.handle_request(request)
    record_calls
    self.status = status
    headers.each { |name, value| response.headers[name] = value }
    self.response_body = body
  end

  private

  def transport
    site_url = helpers.site_url.chomp("/")
    server = ReliefMcp.server(
      answer: PublicResourceResponse.new(site_url: site_url, site_settings: helpers.site_settings, source: "mcp"),
      place_lookups: -> { AgentLimits.place_lookup_allowed?(request.remote_ip) },
      site_title: helpers.site_settings.site_title, site_url: site_url
    )
    # A new server per request (stateless), answering with plain JSON: Rails buffers the response,
    # so the subscriptions/listen stream is declined. Host and Origin checks guard local servers
    # against DNS rebinding; this one is public and read-only behind Rails' own host checks.
    MCP::Server::Transports::StreamableHTTPTransport.new(
      server, stateless: true, enable_json_response: true, serve_subscriptions_listen: false,
      dns_rebinding_protection: false, max_request_bytes: MAX_REQUEST_BYTES, max_initialize_request_bytes: MAX_REQUEST_BYTES
    )
  end

  # Gathered by the MCP.configure hook (config/initializers/mcp.rb) while the request was handled.
  def record_calls
    Current.mcp_calls.each do |call|
      tool = call[:tool_name].presence || call[:method].to_s
      client = AgentCall.client_from(call.dig(:client, :name) || call.dig(:client, "name") || request.user_agent)
      ms = (call[:duration].to_f * 1000).round
      AgentCall.record(channel: "mcp", tool: tool, client: client, ms: ms, error: call[:error].present?)
      Rails.logger.info("[mcp] #{tool} client=#{client} ms=#{ms}#{" error=#{call[:error]}" if call[:error]}")
    end
  end
end
