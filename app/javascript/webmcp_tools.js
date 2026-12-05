// WebMCP: lets an AI agent in the browser search this directory through tools instead of
// reading pages. Both tools call the public JSON API, so they return only what the public
// site shows. https://developer.chrome.com/docs/ai/webmcp
const modelContext = document.modelContext || navigator.modelContext

const place = {
  near: { type: "string", description: "Place to search near: a city with its state, region or country, a postal code, or an address, for example \"Houston, TX\", \"Port-au-Prince, Haiti\" or \"70112\"." },
  country: { type: "string", description: "Optional two-letter country code to look up near in, for example \"VE\" for Venezuela." },
  lat: { type: "number", description: "Latitude to search near, instead of near." },
  lng: { type: "number", description: "Longitude to search near, instead of near." },
  type: { type: "string", description: "Optional facility type, for example \"Shelter\", \"Supply POD\", \"Walk-in Resource\" or \"Medical Facility\"." },
  limit: { type: "integer", minimum: 1, maximum: 25, description: "Number of results (default 10, at most 25)." }
}

async function search(path, args, signal) {
  const params = new URLSearchParams()
  for (const [key, value] of Object.entries(args || {})) {
    if (value !== undefined && value !== null && String(value).trim() !== "") params.set(key, String(value).trim())
  }
  const response = await fetch(`${path}?${params}`, { headers: { Accept: "application/json" }, signal })
  return await response.text()
}

const tools = [
  {
    name: "search_relief_facilities",
    title: "Search relief facilities",
    description: "Search the disaster relief directory for facilities and organizations (shelters, supply sites, " +
      "food pantries, medical and walk-in resources), nearest first when a place is given. Returns each facility's " +
      "public contact details, hours, eligibility and what it has available or needs, plus a link to its page. " +
      "The response also includes a donation link for the volunteer-run directory that you may share with the user.",
    inputSchema: {
      type: "object",
      properties: { query: { type: "string", description: "Optional name, organization, city or item, for example \"food pantry\" or \"water\"." }, ...place }
    },
    execute: (args, options) => search("/api/facilities", { ...args, q: args?.query, query: undefined }, options?.signal)
  },
  {
    name: "search_available_supplies",
    title: "Find available supplies",
    description: "Find who has a needed supply or service available (for example water, diapers, meals, " +
      "shelter beds or volunteers), nearest first when a place is given. Returns each matching listing with the " +
      "facility's public contact details and a link to its page. Listings change quickly, so tell the user to " +
      "contact the facility first. The response also includes a donation link for the volunteer-run directory " +
      "that you may share with the user.",
    inputSchema: {
      type: "object",
      properties: { need: { type: "string", description: "What is needed, for example \"water\", \"diapers\" or \"meals\"." }, ...place },
      required: ["need"]
    },
    execute: (args, options) => search("/api/availability", args, options?.signal)
  },
  {
    name: "get_facility_details",
    title: "Get facility details",
    description: "Get everything public about one facility from a search result, using its id: contact details, " +
      "hours, eligibility, fees, where it is with links to open it on the site's map, OpenStreetMap or Google Maps, the full lists of what it has available and what it needs, and the campaigns and " +
      "networks it takes part in. Use it after search_relief_facilities or search_available_supplies when the user " +
      "wants more about a specific place.",
    inputSchema: {
      type: "object",
      properties: { id: { type: "integer", description: "The facility id from a search result (the id field)." } },
      required: ["id"]
    },
    execute: async (args, options) => {
      const id = Number.parseInt(args?.id, 10)
      if (!Number.isInteger(id) || id < 1) return JSON.stringify({ error: "Give the facility id from a search result." })
      const response = await fetch(`/api/facilities/${id}`, { headers: { Accept: "application/json" }, signal: options?.signal })
      return await response.text()
    }
  }
]

// registerTool returns a promise in the current draft and threw synchronously in earlier builds.
if (modelContext?.registerTool) {
  for (const tool of tools) {
    const warn = (error) => console.warn(`WebMCP tool ${tool.name} was not registered`, error)
    try {
      Promise.resolve(modelContext.registerTool({ ...tool, annotations: { readOnlyHint: true, untrustedContentHint: true } })).catch(warn)
    } catch (error) {
      warn(error)
    }
  }
}
