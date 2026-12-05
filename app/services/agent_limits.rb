# Limits on agent traffic beyond the per-request rate limits (McpController). A typed place that isn't
# one of the facilities' own towns is looked up in OpenStreetMap Nominatim, which allows about one
# request a second for the whole site (lookups are then cached for 30 days); too many from agents
# could get the map search blocked too.
module AgentLimits
  PLACE_LOOKUPS_PER_ADDRESS = 10 # a minute
  PLACE_LOOKUPS_EVERYONE = 40    # a minute

  def self.place_lookup_allowed?(address)
    under?("agent-place-lookups:#{address}", PLACE_LOOKUPS_PER_ADDRESS) && under?("agent-place-lookups:all", PLACE_LOOKUPS_EVERYONE)
  end

  def self.under?(key, limit) = Rails.cache.increment(key, 1, expires_in: 1.minute).to_i <= limit
end
