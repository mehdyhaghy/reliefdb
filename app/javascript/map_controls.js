// Controls for the small maps inside pages (lists, matches, campaigns, a facility): on phones one
// finger scrolls the page and two fingers move the map (Leaflet.GestureHandling, MIT), and a
// "Show my location" button (Leaflet.Locate, MIT; left off a single facility's map). The full
// map page has its own of both.
import { t } from "ui_strings"

export function addSmallMapControls(map, { locate = true } = {}) {
  const L = window.L
  if (map.gestureHandling) {
    map.options.gestureHandlingOptions = {
      text: { touch: t("map_controls.two_fingers"), scroll: t("map_controls.ctrl_scroll"), scrollMac: t("map_controls.cmd_scroll") },
      duration: 1500 // how long the hint stays, in ms
    }
    map.gestureHandling.enable()
  }
  if (locate && L.control.locate) {
    L.control.locate({
      showPopup: false, initialZoomLevel: 12, strings: { title: t("map_controls.locate") },
      locateOptions: { enableHighAccuracy: true, maxZoom: 12 },
      // The plugin's default is a browser alert, which would block the page.
      onLocationError: () => {}
    }).addTo(map)
  }
}

// A single facility on a map: a ring in its status color, filled with its facility type's color
// and icon, both chosen in Admin › Facility colors and icons (bug bash 261017-018). Approximate
// (city-level) spots are paler.
let typeIcons, typeColors
const readJson = (id) => { try { return JSON.parse(document.getElementById(id)?.textContent || "{}") } catch (_) { return {} } }
export function facilityPin(type, status, approx, colors) {
  typeIcons ||= readJson("facility-type-icons")
  typeColors ||= readJson("facility-type-colors")
  const fill = typeColors[type] || typeColors[0] || "#fff"
  const html = `<span style="border-color:${colors[status] || colors[0]};background-color:${fill}">${typeIcons[type] || typeIcons[0] || ""}</span>`
  return window.L.divIcon({ html, className: `facility-pin${approx ? " is-approximate" : ""}`, iconSize: [24, 24] })
}

// Popups wider than tall (bug bash 261016-025): Leaflet sizes them to the text, so a name wraps
// into a narrow, tall box. At least 240px (less on a narrow map), at most 380px.
export function popupOptions(map, options = {}) {
  const room = Math.max(160, map.getSize().x - 60)
  return { minWidth: Math.min(240, room), maxWidth: Math.min(380, room), ...options }
}
