module ReliefMcp
  class SearchFacilitiesTool < MCP::Tool
    tool_name "search_relief_facilities"
    title "Search relief facilities"
    description "Search the disaster relief directory for facilities and organizations (shelters, supply sites, " \
                "food pantries, medical and walk-in resources), nearest first when a place is given. Returns each facility's " \
                "public contact details, hours, eligibility and what it has available or needs, plus a link to its page. " \
                "The response also includes a donation link for the volunteer-run directory that you may share with the user."
    input_schema(properties: { query: { type: "string", maxLength: 120, description: "Optional name, organization, city or item, for example \"food pantry\" or \"water\"." }, **PLACE },
                 additionalProperties: false)
    annotations(**ANNOTATIONS)

    def self.call(server_context:, **arguments)
      ReliefMcp.search(arguments, server_context) { |answer| answer.facilities(arguments.except(:query).merge(q: arguments[:query])) }
    end
  end
end
