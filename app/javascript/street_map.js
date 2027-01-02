// The street map under the facility map: OpenStreetMap's vector tiles drawn by MapLibre GL
// (BSD-3-Clause) inside Leaflet (maplibre-gl-leaflet, ISC), with place names in the page's language
// (bug bash 261011-76). The tiles carry every name as data, so the language is chosen here. A browser
// that can't draw it (no WebGL 2, too old for MapLibre) gets OpenStreetMap's image tiles, whose names
// are in each country's own language.
const IMAGE_TILES = "https://tile.openstreetmap.org/{z}/{x}/{y}.png"
const ATTRIBUTION = '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
const LANGUAGE = (document.documentElement.lang || "en").split("-")[0]

const addImageTiles = (map, maxZoom) => window.L.tileLayer(IMAGE_TILES, { maxZoom, attribution: ATTRIBUTION }).addTo(map)

// The page's language, then English, then the name on the spot.
function localize(style) {
  const fields = [...new Set([`name_${LANGUAGE}`, "name_en", "name"])].map((field) => ["get", field])
  for (const layer of style.layers) {
    const text = layer.layout?.["text-field"]
    if (Array.isArray(text) && text[0] === "coalesce") layer.layout["text-field"] = ["coalesce", ...fields]
  }
  return style
}

function canDraw() {
  const gl = document.createElement("canvas").getContext("webgl2")
  gl?.getExtension("WEBGL_lose_context")?.loseContext()
  return Boolean(gl)
}

export async function addStreetMap(map, { maxZoom = 19 } = {}) {
  let removed = false
  map.on("unload", () => { removed = true })
  try {
    const assets = JSON.parse(document.getElementById("street-map-assets").textContent)
    if (!canDraw()) throw new Error("WebGL 2 is not available")
    const [maplibre, style] = await Promise.all([
      import("maplibre-gl"),
      fetch(assets.style).then((response) => { if (!response.ok) throw new Error(`Map style: ${response.status}`); return response.json() })
    ])
    window.maplibregl = maplibre
    maplibre.setWorkerUrl(assets.worker)
    await import("leaflet-maplibre-gl")
    if (removed) return
    const layer = window.L.maplibreGL({ style: localize(style), attributionControl: { customAttribution: ATTRIBUTION } }).addTo(map)
    // Nothing drawn yet and the tiles fail (service down or blocked): use the image tiles.
    const gl = layer.getMaplibreMap()
    let drawn = false
    gl.on("sourcedata", (event) => { if (event.tile) drawn = true })
    gl.on("error", () => {
      if (drawn || removed || !map.hasLayer(layer)) return
      map.removeLayer(layer)
      addImageTiles(map, maxZoom)
    })
  } catch (error) {
    console.warn("Street map: using image tiles.", error)
    if (!removed) addImageTiles(map, maxZoom)
  }
}
