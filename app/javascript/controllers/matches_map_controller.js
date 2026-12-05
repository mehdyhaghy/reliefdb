// Map of the facilities that match a facility's needs or availability (Leaflet + OpenStreetMap tiles).
import { Controller } from "@hotwired/stimulus"
import { fillWorldWidth, mainPoints } from "map_bounds"
import { addSmallMapControls, popupOptions } from "map_controls"

export default class extends Controller {
  // points: [[lat, lng, name, url, items]]; home: [lat, lng, name] or empty
  // radiusMiles: the chosen match radius around the facility (0 for any distance)
  static values = { points: Array, home: Array, radiusMiles: Number }

  connect() {
    const L = window.L
    if (!L || !this.pointsValue.length) return
    this.map = L.map(this.element, { scrollWheelZoom: false, zoomSnap: 0.25 })
    fillWorldWidth(this.map)
    addSmallMapControls(this.map)
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      maxZoom: 19, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
    }).addTo(this.map)
    // Facilities at the same spot (no town: the country's centre) show as one count marker with a
    // list, instead of dots drawn on top of each other (bug bash 261016-02).
    const spots = new Map()
    this.pointsValue.forEach((point) => {
      const key = `${point[0]},${point[1]}`
      spots.set(key, [...(spots.get(key) || []), point])
    })
    spots.forEach((points) => {
      const [lat, lng] = points[0]
      const popup = document.createElement("div")
      for (const [, , name, url, items] of points) {
        const link = document.createElement("a"); link.href = url; link.textContent = name
        const list = document.createElement("p"); list.textContent = items
        popup.append(link, list)
      }
      const marker = points.length > 1
        ? L.marker([lat, lng], { icon: L.divIcon({ html: `<div><span>${points.length}</span></div>`, className: "marker-cluster", iconSize: L.point(34, 34) }) })
        : L.circleMarker([lat, lng], { radius: 8, weight: 2, color: "#ffffff", fillColor: "#17665b", fillOpacity: 1 })
      marker.bindPopup(popup, popupOptions(this.map, { maxHeight: 280 })).addTo(this.map)
    })
    if (this.homeValue.length) {
      const [lat, lng, name] = this.homeValue
      L.circleMarker([lat, lng], { radius: 10, weight: 3, color: "#ffffff", fillColor: "#a33127", fillOpacity: 1 }).bindTooltip(name).addTo(this.map)
      // The radius as a circle, and the view zoomed to it, so the map shows the area searched.
      if (this.radiusMilesValue > 0) {
        const meters = this.radiusMilesValue * 1609.344
        L.circle([lat, lng], { radius: meters, color: "#17665b", weight: 1, fillOpacity: 0.05, interactive: false }).addTo(this.map)
        return this.map.fitBounds(L.latLng(lat, lng).toBounds(meters * 2), { padding: [12, 12] })
      }
    }
    // The facility itself always stays in view; stray matches do not widen it.
    const home = this.homeValue.length ? [this.homeValue.slice(0, 2)] : []
    this.map.fitBounds([...mainPoints(this.pointsValue.map(([lat, lng]) => [lat, lng])), ...home], { padding: [24, 24], maxZoom: 13 })
  }

  disconnect() {
    this.map?.remove()
  }
}
