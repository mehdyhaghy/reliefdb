// "Find on map" in the facility form: looks up the typed address on the server (US Census, then
// OpenStreetMap) and lists up to three matches with a standard address. "Use this" fills the
// address fields and the map position; the pin on the small map can then be dragged to correct it.
// Saving without picking keeps the address as typed and the background geocoder places it as before.
import { Controller } from "@hotwired/stimulus"
import { addSmallMapControls } from "map_controls"

const FIELDS = ["address", "town", "parish", "state", "zip", "country"]

export default class extends Controller {
  static targets = ["button", "results", "map"]
  static values = { url: String, strings: Object }

  connect() {
    this.form = this.element.closest("form")
    const lat = parseFloat(this.input("latitude").value), lng = parseFloat(this.input("longitude").value)
    if (Number.isFinite(lat) && Number.isFinite(lng)) this.showPin(lat, lng, 15)
  }

  disconnect() { this.map?.remove() }

  input(name) { return this.form.elements[`shelter[${name}]`] }
  text(key) { return this.stringsValue[key] || key }

  async check() {
    const url = new URL(this.urlValue, location.href)
    for (const name of FIELDS) url.searchParams.set(name, this.input(name)?.value || "")
    this.buttonTarget.disabled = true
    this.say(this.text("checking"))
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" } })
      const data = await response.json()
      if (!response.ok) return this.say(data.error || this.text("failed"))
      if (!data.candidates.length) return this.say(this.text("no_match"))
      this.list(data.candidates)
    } catch (_) {
      this.say(this.text("failed"))
    } finally {
      this.buttonTarget.disabled = false
    }
  }

  say(message) {
    this.resultsTarget.replaceChildren()
    const note = document.createElement("p")
    note.className = "field-help"
    note.textContent = message
    this.resultsTarget.append(note)
  }

  list(candidates) {
    const list = document.createElement("ul")
    list.className = "address-check-list"
    for (const candidate of candidates) {
      const item = document.createElement("li")
      const label = document.createElement("span")
      label.className = "address-check-label"
      label.textContent = candidate.label
      const precision = document.createElement("span")
      precision.className = "address-check-precision"
      precision.textContent = this.text(`precision_${candidate.precision}`)
      const use = document.createElement("button")
      use.type = "button"
      use.className = "btn btn-secondary btn-small"
      use.textContent = this.text("use_this")
      use.addEventListener("click", () => this.use(candidate))
      item.append(label, precision, use)
      list.append(item)
    }
    this.resultsTarget.replaceChildren(list)
  }

  use(candidate) {
    for (const [name, value] of Object.entries(candidate.fields || {})) {
      const field = this.input(name)
      if (!field || value == null) continue
      // The street replaces only the address's first line; directions or a suite on later lines stay.
      if (name === "address") field.value = [value, ...field.value.split(/\r?\n/).slice(1)].join("\n")
      else field.value = value
    }
    this.setPosition(candidate.latitude, candidate.longitude, candidate.source, candidate.precision)
    this.showPin(candidate.latitude, candidate.longitude, candidate.precision === "address" || candidate.precision === "exact" ? 16 : 11)
    this.say(this.text("used"))
  }

  setPosition(lat, lng, source = "", precision = "") {
    this.input("latitude").value = lat.toFixed(6)
    this.input("longitude").value = lng.toFixed(6)
    this.input("position_source").value = source
    this.input("position_precision").value = precision
  }

  showPin(lat, lng, zoom) {
    const L = window.L
    if (!L || !this.hasMapTarget) return
    this.mapTarget.hidden = false
    if (!this.map) {
      this.map = L.map(this.mapTarget, { scrollWheelZoom: false })
      L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
        maxZoom: 19, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
      }).addTo(this.map)
      addSmallMapControls(this.map, { locate: false })
      const icon = L.divIcon({ html: "<span></span>", className: "address-check-pin", iconSize: [26, 26] })
      this.pin = L.marker([lat, lng], { icon, draggable: true, title: this.text("drag_pin") }).addTo(this.map)
      // A dragged pin is a hand-set position: saved as manual and exact.
      this.pin.on("dragend", () => {
        const point = this.pin.getLatLng()
        this.setPosition(point.lat, point.lng)
        this.say(this.text("dragged"))
      })
    }
    this.pin.setLatLng([lat, lng])
    this.map.setView([lat, lng], zoom)
  }
}
