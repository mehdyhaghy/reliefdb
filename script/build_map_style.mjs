// Writes app/assets/maps/street-map.json, the look of the street map (app/javascript/street_map.js),
// from VersaTiles Style (MIT; only needed to run this, so it is not in package.json):
//   bun add --no-save @versatiles/style@9.3.1 && bun script/build_map_style.mjs
// Labels are generated in English; street_map.js changes them to the page's language.
import { osm } from "@versatiles/style"
import { writeFileSync } from "node:fs"

const style = osm({ theme: "classic", text: { language: "en" }, projection: "mercator" })
// Fonts come from the visitor's device and icons are left out, so the map asks only OpenStreetMap for data.
delete style.glyphs
delete style.sprite
delete style.sky
delete style.metadata
style.name = "Street map"
const source = Object.keys(style.sources)[0]
style.sources[source] = {
  type: "vector", tiles: ["https://vector.openstreetmap.org/shortbread_v1/{z}/{x}/{y}.mvt"], minzoom: 0, maxzoom: 14
}
style.layers = style.layers.filter((layer) => {
  if (Object.keys(layer.paint || {}).some((key) => key.endsWith("-pattern"))) return false
  if (layer.type !== "symbol") return true
  for (const key of Object.keys(layer.layout)) if (key.startsWith("icon-")) delete layer.layout[key]
  for (const key of Object.keys(layer.paint || {})) if (key.startsWith("icon-")) delete layer.paint[key]
  if (!layer.layout["text-field"]) return false
  layer.layout["text-font"] = [/bold/.test(layer.layout["text-font"]?.[0]) ? "Arial Bold" : "Arial", "sans-serif"]
  return true
})
writeFileSync(new URL("../app/assets/maps/street-map.json", import.meta.url), `${JSON.stringify(style)}\n`)
