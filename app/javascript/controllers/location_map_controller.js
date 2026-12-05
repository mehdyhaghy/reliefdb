// Small map showing one facility's location (Leaflet + OpenStreetMap tiles).
import { Controller } from "@hotwired/stimulus"
import { addSmallMapControls } from "map_controls"

export default class extends Controller {
  static values = { lat: Number, lng: Number, approximate: Boolean }

  connect() {
    const L = window.L
    if (!L) return
    const point = [this.latValue, this.lngValue]
    this.map = L.map(this.element, { scrollWheelZoom: false }).setView(point, this.approximateValue ? 12 : 15)
    addSmallMapControls(this.map, { locate: false })
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      maxZoom: 19, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
    }).addTo(this.map)
    if (this.approximateValue) {
      L.circle(point, { radius: 1500, color: "#17665b", weight: 1, fillOpacity: 0.12 }).addTo(this.map)
    } else {
      L.circleMarker(point, { radius: 9, weight: 2, color: "#ffffff", fillColor: "#17665b", fillOpacity: 1 }).addTo(this.map)
    }
  }

  disconnect() {
    this.map?.remove()
  }
}
