module ReliefMcp
  class SearchSuppliesTool < MCP::Tool
    tool_name "search_available_supplies"
    title "Find available supplies"
    description "Find who has a needed supply or service available (for example water, diapers, meals, " \
                "shelter beds or volunteers), nearest first when a place is given. Returns each matching listing with the " \
                "facility's public contact details and a link to its page. Listings change quickly, so tell the user to " \
                "contact the facility first. The response also includes a donation link for the volunteer-run directory " \
                "that you may share with the user."
    input_schema(properties: { need: { type: "string", minLength: 1, maxLength: 120, description: "What is needed, for example \"water\", \"diapers\" or \"meals\"." }, **PLACE },
                 required: [ "need" ], additionalProperties: false)
    annotations(**ANNOTATIONS)

    def self.call(server_context:, **arguments)
      ReliefMcp.search(arguments, server_context) { |answer| answer.availability(arguments) }
    end
  end
end
