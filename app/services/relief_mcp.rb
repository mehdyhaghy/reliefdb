# The public MCP server at /mcp (McpController): the same read-only searches as the JSON API and the
# WebMCP tools in the browser, for agents that connect over Streamable HTTP. Stateless (MCP
# 2026-07-28): a new server per request, so any web container answers any call.
module ReliefMcp
  INSTRUCTIONS = "A volunteer-run directory of disaster relief facilities and organizations: shelters, supply sites, " \
                 "food pantries, medical and walk-in resources, and what each has available or needs. Search by place " \
                 "for the nearest first. Listings change quickly, so tell people to contact a facility before going.".freeze

  # answer: a PublicResourceResponse; place_lookups: whether this caller may look up a typed place now.
  def self.server(answer:, place_lookups:, site_title:, site_url:)
    MCP::Server.new(name: "reliefdb", title: site_title, version: "1.0.0", website_url: site_url,
                    instructions: INSTRUCTIONS, tools: [ SearchFacilitiesTool, SearchSuppliesTool, FacilityDetailsTool ], capabilities: { tools: {} },
                    server_context: { answer: answer, place_lookups: place_lookups })
  end

  # Search parameters shared by the two search tools; bounded so a call can't be made expensive.
  PLACE = {
    near: { type: "string", maxLength: 120, description: "Place to search near: a city with its state, region or country, a postal code, or an address, for example \"Houston, TX\", \"Port-au-Prince, Haiti\" or \"70112\"." },
    country: { type: "string", pattern: "^[A-Za-z]{2}$", description: "Optional two-letter country code to look up near in, for example \"VE\" for Venezuela." },
    lat: { type: "number", minimum: -90, maximum: 90, description: "Latitude to search near, instead of near." },
    lng: { type: "number", minimum: -180, maximum: 180, description: "Longitude to search near, instead of near." },
    type: { type: "string", maxLength: 60, description: "Optional facility type, for example \"Shelter\", \"Supply POD\", \"Walk-in Resource\" or \"Medical Facility\"." },
    limit: { type: "integer", minimum: 1, maximum: 25, description: "Number of results (default 10, at most 25)." }
  }.freeze

  ANNOTATIONS = { read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false }.freeze

  # The tool result: the same JSON the API returns, as text and as structured content.
  def self.reply(result)
    MCP::Tool::Response.new([ { type: "text", text: result.body.to_json } ], structured_content: result.body, error: !result.ok?)
  end

  # Runs a search unless a typed place would need a lookup this caller isn't allowed right now.
  def self.search(arguments, server_context)
    if arguments[:near].present? && !(arguments[:lat].present? && arguments[:lng].present?) && !server_context[:place_lookups].call
      return reply(PublicResourceResponse::Result.new(:too_many_requests, { error: "Too many place lookups; wait a minute, or give lat and lng instead of near." }))
    end
    reply(yield(server_context[:answer]))
  end
end
