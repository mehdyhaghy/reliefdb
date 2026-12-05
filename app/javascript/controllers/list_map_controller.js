// Small map over the Facilities and Availability/Needs lists, like the one on the matches
// page (bug bash 261011-19): the listed facilities, clustered, zoomed to where they are.
// It asks the map's points endpoint with the list's own filters and redraws when they change.
// Facilities at the same spot are one count marker listing them, and a line under the map says
// how many facilities are on it and how many have no position (bug bash 261016-025, -030).
import { Controller } from "@hotwired/stimulus"
import { fillWorldWidth, mainPoints } from "map_bounds"
import { addSmallMapControls, facilityPin, popupOptions } from "map_controls"

const STATUS_COLORS = { 0: "#6b7280", 1: "#1a7f37", 2: "#7c3aed", 3: "#c62828" }
const MAX_ZOOM = 19
const wrapLng = (lng) => ((((lng + 180) % 360) + 360) % 360) - 180

export default class extends Controller {
  static values = { pointsUrl: String, detailsUrl: String, showUrl: String, empty: String, mapped: Object, unmapped: Object }

  connect() {
    const L = window.L
    if (!L || !window.Supercluster) return
    this.map = L.map(this.element, { scrollWheelZoom: false, worldCopyJump: true, zoomSnap: 0.25 }).setView([20, 0], 2)
    fillWorldWidth(this.map)
    addSmallMapControls(this.map)
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      maxZoom: MAX_ZOOM, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
    }).addTo(this.map)
    this.layer = L.layerGroup().addTo(this.map)
    this.map.on("moveend", () => this.draw())
    this.reload = () => this.load()
    document.addEventListener("grid:filtered", this.reload)
    window.addEventListener("popstate", this.reload)
    this.load()
  }

  disconnect() {
    document.removeEventListener("grid:filtered", this.reload)
    window.removeEventListener("popstate", this.reload)
    this.map?.remove()
  }

  async load() {
    const url = new URL(this.pointsUrlValue, location.href)
    new URLSearchParams(location.search).forEach((value, key) => { if (!["page", "linesperpage", "sort"].includes(key)) url.searchParams.set(key, value) })
    url.searchParams.set("from_list", "1")
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" } })
      if (!response.ok) return
      const data = await response.json()
      this.points = data.ids.map((id, i) => [id, data.lat[i], data.lng[i], data.status[i], data.approx[i], data.type[i]])
      const spots = new Map()
      for (const point of this.points) spots.set(`${point[1]},${point[2]}`, [...(spots.get(`${point[1]},${point[2]}`) || []), point])
      this.spots = [...spots.values()]
      this.index = new window.Supercluster({
        radius: 50, maxZoom: MAX_ZOOM, map: (props) => ({ n: props.n }), reduce: (sum, props) => { sum.n += props.n }
      }).load(this.spots.map((spot, i) => (
        { type: "Feature", properties: { i, n: spot.length }, geometry: { type: "Point", coordinates: [spot[0][2], spot[0][1]] } }
      )))
      this.showSummary(this.points.length, data.unmapped || 0)
      if (this.points.length) {
        this.map.fitBounds(window.L.latLngBounds(mainPoints(this.points.map(([, lat, lng]) => [lat, lng]))), { maxZoom: 12, padding: [16, 16] })
      }
      this.showNote(this.points.length ? "" : this.emptyValue)
      this.draw()
    } catch (_) { /* the list works without its map */ }
  }

  // Says so when none of the listed facilities has a map position, instead of an empty world map.
  showNote(text) {
    this.note?.remove()
    this.note = null
    if (!text) return
    this.note = document.createElement("p")
    this.note.className = "list-map-note"
    this.note.textContent = text
    this.element.append(this.note)
  }

  showSummary(mapped, unmapped) {
    const summary = this.element.parentElement?.querySelector(".list-map-summary")
    if (!summary) return
    const phrase = (forms, count) => (count === 1 ? forms.one : forms.other).replace("%{count}", count.toLocaleString(document.documentElement.lang))
    summary.textContent = [phrase(this.mappedValue, mapped), unmapped ? phrase(this.unmappedValue, unmapped) : null].filter(Boolean).join(" · ")
  }

  // A marker with a count: its facilities, or a spot shared by several.
  countMarker(lat, lng, count, label) {
    const size = count < 100 ? 32 : count < 1000 ? 40 : 48
    return window.L.marker([lat, lng], {
      icon: window.L.divIcon({ html: `<div><span>${label}</span></div>`, className: "marker-cluster", iconSize: window.L.point(size, size) })
    })
  }

  draw() {
    if (!this.index) return
    const L = window.L
    const bounds = this.map.getBounds()
    const wide = bounds.getEast() - bounds.getWest() >= 360
    const box = [wide ? -180 : wrapLng(bounds.getWest()), Math.max(-85, bounds.getSouth()), wide ? 180 : wrapLng(bounds.getEast()), Math.min(85, bounds.getNorth())]
    this.layer.clearLayers()
    for (const feature of this.index.getClusters(box, Math.floor(this.map.getZoom()))) {
      const [lng, lat] = feature.geometry.coordinates
      if (feature.properties.cluster) {
        const count = feature.properties.n
        const marker = this.countMarker(lat, lng, count, count >= 1000 ? `${Math.round(count / 100) / 10}k` : count)
        marker.on("click", () => this.map.setView([lat, lng], Math.min(this.index.getClusterExpansionZoom(feature.properties.cluster_id), MAX_ZOOM)))
        this.layer.addLayer(marker)
      } else if (feature.properties.n > 1) {
        const spot = this.spots[feature.properties.i]
        const marker = this.countMarker(lat, lng, spot.length, spot.length)
        marker.on("click", () => this.openSpot(spot.map(([id]) => id), [lat, lng]))
        this.layer.addLayer(marker)
      } else {
        const [id, , , status, approx, type] = this.spots[feature.properties.i][0]
        const marker = L.marker([lat, lng], { icon: facilityPin(type, status, approx, STATUS_COLORS) })
        marker.on("click", () => this.open(id, [lat, lng]))
        this.layer.addLayer(marker)
      }
    }
  }

  // The names of the facilities sharing a spot, as links (up to 100, the details limit).
  async openSpot(ids, latlng) {
    const box = document.createElement("div")
    box.className = "list-map-spot"
    box.textContent = "…"
    window.L.popup(popupOptions(this.map, { offset: [0, -8], maxHeight: 260 })).setLatLng(latlng).setContent(box).openOn(this.map)
    try {
      const response = await fetch(`${this.detailsUrlValue}?ids=${ids.slice(0, 100).join(",")}`, { headers: { Accept: "application/json" } })
      const details = await response.json()
      box.replaceChildren(...ids.slice(0, 100).map((id) => {
        const link = document.createElement("a")
        link.href = `${this.showUrlValue}/${id}`
        link.textContent = details[id]?.[0] || `#${id}`
        return link
      }))
    } catch (_) { box.textContent = ids.length }
  }

  // The facility's name as a link, fetched when its dot is clicked.
  async open(id, latlng) {
    const link = document.createElement("a")
    link.href = `${this.showUrlValue}/${id}`
    link.textContent = "…"
    window.L.popup(popupOptions(this.map, { offset: [0, -4] })).setLatLng(latlng).setContent(link).openOn(this.map)
    try {
      const response = await fetch(`${this.detailsUrlValue}?ids=${id}`, { headers: { Accept: "application/json" } })
      const [name, town, state] = (await response.json())[id] || []
      link.textContent = [name, [town, state].filter(Boolean).join(", ")].filter(Boolean).join(" · ") || `#${id}`
    } catch (_) { link.textContent = `#${id}` }
  }
}
