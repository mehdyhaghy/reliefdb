module ReliefMcp
  class FacilityDetailsTool < MCP::Tool
    tool_name "get_facility_details"
    title "Get facility details"
    description "Get everything public about one facility from a search result, using its id: contact details, " \
                "hours, eligibility, fees, where it is with links to open it on the site's map, OpenStreetMap or Google Maps, " \
                "the full lists of what it has available and what it needs, and the campaigns and networks it takes part in. " \
                "Use it after search_relief_facilities or search_available_supplies when the user wants more about a specific place."
    input_schema(properties: { id: { type: "integer", minimum: 1, description: "The facility id from a search result (the id field)." } },
                 required: [ "id" ], additionalProperties: false)
    annotations(**ANNOTATIONS)

    def self.call(id:, server_context:)
      ReliefMcp.reply(server_context[:answer].facility(id))
    end
  end
end
