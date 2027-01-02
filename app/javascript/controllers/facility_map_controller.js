// Facility map: Leaflet (BSD-2-Clause) over OpenStreetMap (street_map.js), clustered in the browser by
// Supercluster (ISC). Both load as classic scripts on the map page (window.L, window.Supercluster).
// Points arrive as compact arrays; names are fetched only for popups and the side list.
import { Controller } from "@hotwired/stimulus"
import { fillWorldWidth, mainPoints } from "map_bounds"
import { facilityPin, popupOptions } from "map_controls"
import { addStreetMap } from "street_map"
import { t } from "ui_strings"

const STATUS_COLORS = { 0: "#6b7280", 1: "#1a7f37", 2: "#7c3aed", 3: "#c62828" }
const LIST_SIZE = 30
// Clusters stay together up to the map's closest zoom, so facilities at the same spot open as a list.
const MAX_ZOOM = 19
const DETAILS_BATCH = 100
const wrapLng = (lng) => ((((lng + 180) % 360) + 360) % 360) - 180
// First visit (no shared view in the URL) opens on the continental United States.
const US_BOUNDS = [[24.4, -125.0], [49.4, -66.9]]
const LANG = document.documentElement.lang || "en"
// Miles on English pages, kilometres in the other languages (DistanceHelper).
const METRIC = !LANG.startsWith("en")
// Pluralized interface text: js.facility_map.<key>.one / .other (other when a form is missing).
const tn = (key, count, vars = {}) => {
  const full = `facility_map.${key}.${new Intl.PluralRules(LANG).select(count)}`
  const text = t(full, { count, ...vars })
  return text === full ? t(`facility_map.${key}.other`, { count, ...vars }) : text
}

export default class extends Controller {
  static targets = ["map", "query", "type", "closed", "close", "place", "country", "status", "list", "listLink", "form", "moreToggle"]
  static values = { url: String, detailsUrl: String, locateUrl: String, reverseUrl: String, showUrl: String, campaign: String, country: String, state: String, town: String, item: String, category: String, kind: String }

  connect() {
    const L = window.L
    if (!L) { this.statusTarget.textContent = t("facility_map.map_unavailable"); return }
    // A shared link restores the view (lat, lng, zoom) and the open facility (facility).
    const url = new URLSearchParams(location.search)
    const view = ["lat", "lng", "zoom"].map((key) => parseFloat(url.get(key)))
    this.sharedView = view.every(Number.isFinite) && Math.abs(view[0]) <= 90 && Math.abs(view[1]) <= 180
    this.selected = parseInt(url.get("facility"), 10) || null
    // Gentler wheel and trackpad zoom: 125px of scrolling per zoom level (Leaflet's default is 60; 150 was too slow),
    // in quarter steps (a small scroll otherwise jumps a whole level); the +/- buttons keep whole steps.
    this.map = L.map(this.mapTarget, {
      preferCanvas: true, maxZoom: MAX_ZOOM, worldCopyJump: true, wheelPxPerZoomLevel: 125, wheelDebounceTime: 80, zoomSnap: 0.25, zoomDelta: 1
    })
    fillWorldWidth(this.map)
    // Otherwise start on the country from the link or the user's profile, else the whole world.
    if (this.sharedView) this.map.setView([view[0], view[1]], Math.min(Math.max(Math.round(view[2] * 4) / 4, 2), 19))
    else this.showCountry(this.country)
    addStreetMap(this.map, { maxZoom: MAX_ZOOM })
    this.layer = L.layerGroup().addTo(this.map)
    // A map move keeps the rows "Show more" added; a phone swipe over the map moves it (bug bash 261016-022).
    this.map.on("moveend", () => { this.drawClusters(); this.renderList({ keep: true }); this.updateUrl() })
    this.details = new Map()
    // Back and Forward step through searches (each search is a history entry; panning is not).
    this.onPopState = () => this.restoreFromUrl()
    window.addEventListener("popstate", this.onPopState)
    this.load({ fit: !this.sharedView }).then(() => {
      if (this.placeTarget.value) this.locate({ move: !this.sharedView })
      if (this.selected) this.focusMarker(this.selected, { move: !this.sharedView })
    })
  }

  get country() {
    return this.hasCountryTarget ? this.countryTarget.value : (this.countryValue || "US")
  }

  changeCountry() {
    this.showCountry(this.country)
    this.updateUrl({ push: true })
  }

  // Moves the view to a country (the continental US for "US", the world for "ALL").
  async showCountry(code) {
    // Typing in the picker changes the country on every key; only the latest choice moves the map.
    this.countryRequest = (this.countryRequest || 0) + 1
    const request = this.countryRequest
    if (!code || code === "US") return this.map.fitBounds(US_BOUNDS)
    if (code === "ALL") return this.map.setView([20, 0], 2)
    const option = this.hasCountryTarget ? this.countryTarget.selectedOptions[0] : null
    const name = option?.dataset.name || option?.text || code
    try {
      const response = await fetch(`${this.locateUrlValue}?${new URLSearchParams({ q: name, country: code })}`, { headers: { Accept: "application/json" } })
      if (!response.ok) throw new Error()
      const place = await response.json()
      if (request !== this.countryRequest) return
      // Far-off islands (Norway's Bouvet Island, France overseas) stretch the bounds over oceans: centre on the mainland instead.
      const [[south, west], [north, east]] = place.bounds || [[0, 0], [0, 0]]
      if (place.bounds && north - south < 40 && east - west < 60) this.map.fitBounds(place.bounds, { maxZoom: 8 })
      else this.map.setView([place.lat, place.lng], 5)
    } catch {
      if (request === this.countryRequest) this.statusTarget.textContent = t("facility_map.country_not_found", { name })
    }
  }

  disconnect() {
    window.removeEventListener("popstate", this.onPopState)
    this.map?.remove()
  }

  search(event) {
    event?.preventDefault()
    this.load({ fit: true, push: true })
  }

  // A type in the color key: show only that type, or all types when it is already chosen.
  pickType(event) {
    const type = event.currentTarget.dataset.type
    this.typeTarget.value = this.typeTarget.value === type ? "" : type
    this.search()
  }

  // Phones: shows or hides the fields under "More options".
  toggleMore() {
    this.showMore(!this.formTarget.classList.contains("is-open"))
  }

  showMore(open) {
    if (!this.hasMoreToggleTarget) return
    this.formTarget.classList.toggle("is-open", open)
    this.moreToggleTarget.setAttribute("aria-expanded", open)
  }

  // "Search [what] near [where]": with a place, load the matches and center on the place.
  async find(event) {
    event?.preventDefault()
    if (!this.placeTarget.value.trim()) { this.clearOrigin(); return this.load({ fit: true, push: true }) }
    await this.load({ fit: false, push: true })
    this.locate({ move: true })
  }

  // Back or Forward to an earlier search: put its words, filters and view back and redraw.
  async restoreFromUrl() {
    const url = new URLSearchParams(location.search)
    this.queryTarget.value = url.get("q") || ""
    this.typeTarget.value = url.get("type") || ""
    this.placeTarget.value = url.get("near") || ""
    if (this.hasClosedTarget) this.closedTarget.checked = url.get("closed") === "1"
    if (this.hasCloseTarget) this.closeTarget.checked = url.get("close") === "1"
    if (this.hasCountryTarget && url.get("country") && [...this.countryTarget.options].some((option) => option.value === url.get("country"))) {
      this.countryTarget.value = url.get("country")
    }
    this.clearOrigin()
    this.map.closePopup()
    this.selected = parseInt(url.get("facility"), 10) || null
    const view = ["lat", "lng", "zoom"].map((key) => parseFloat(url.get(key)))
    if (view.every(Number.isFinite)) this.map.setView([view[0], view[1]], view[2], { animate: false })
    await this.load({ fit: false })
    if (this.placeTarget.value) this.locate({ move: false })
    if (this.selected) this.focusMarker(this.selected, { move: false })
  }

  clearOrigin() {
    this.origin = null
    this.originMarker?.remove()
    this.originMarker = null
  }

  async load({ fit = false, push = false } = {}) {
    const params = this.searchParams()
    this.updateUrl({ push })
    // A filter in use is never left folded away (the color key and Back can set one).
    if (this.typeTarget.value || params.get("close") === "1" || params.get("closed") === "1") this.showMore(true)
    this.statusTarget.textContent = t("facility_map.loading")
    try {
      const response = await fetch(`${this.urlValue}?${params}`, { headers: { Accept: "application/json" } })
      if (!response.ok) throw new Error(response.status === 429 ? t("facility_map.too_many_searches") : t("facility_map.load_failed"))
      const data = await response.json()
      this.types = data.types
      this.statuses = data.statuses
      this.corrected = data.corrected
      // [id, lat, lng, type, status, approximate]
      this.points = data.ids.map((id, i) => [id, data.lat[i], data.lng[i], data.type[i], data.status[i], data.approx[i]])
      this.pointsById = new Map(this.points.map((point) => [point[0], point]))
      this.index = new window.Supercluster({ radius: 50, maxZoom: MAX_ZOOM }).load(this.points.map((point, i) => (
        { type: "Feature", properties: { i }, geometry: { type: "Point", coordinates: [point[2], point[1]] } }
      )))
      this.draw(fit)
    } catch (error) {
      this.statusTarget.textContent = error.message
    }
  }

  draw(fit) {
    const count = tn("count", this.points.length, { formatted: this.points.length.toLocaleString(LANG) })
    this.statusTarget.textContent = this.corrected
      ? t("facility_map.corrected", { typed: this.queryTarget.value.trim(), corrected: this.corrected, count })
      : count
    const filtered = this.queryTarget.value.trim() || this.typeTarget.value || this.campaignValue || this.stateValue || this.townValue || this.itemValue || this.categoryValue || this.kindValue
    if (fit && filtered && this.points.length && !this.origin) {
      this.map.fitBounds(window.L.latLngBounds(mainPoints(this.points.map(([, lat, lng]) => [lat, lng]))), { maxZoom: 13, padding: [24, 24] })
    }
    this.drawClusters()
    this.renderList()
  }

  // Draws only what is in view: count bubbles for clusters, dots for single facilities.
  drawClusters() {
    if (!this.index) return
    const L = window.L
    const bounds = this.map.getBounds()
    const wide = bounds.getEast() - bounds.getWest() >= 360
    const box = [wide ? -180 : wrapLng(bounds.getWest()), Math.max(-85, bounds.getSouth()), wide ? 180 : wrapLng(bounds.getEast()), Math.min(85, bounds.getNorth())]
    this.layer.clearLayers()
    for (const feature of this.index.getClusters(box, Math.floor(this.map.getZoom()))) {
      const [lng, lat] = feature.geometry.coordinates
      if (feature.properties.cluster) {
        const count = feature.properties.point_count
        const size = count < 100 ? 36 : count < 1000 ? 44 : 52
        const marker = L.marker([lat, lng], {
          icon: L.divIcon({ html: `<div><span>${feature.properties.point_count_abbreviated}</span></div>`, className: "marker-cluster", iconSize: L.point(size, size) }),
          title: tn("count", count, { formatted: count.toLocaleString(LANG) })
        })
        marker.on("click", () => this.openCluster(feature, [lat, lng]))
        this.layer.addLayer(marker)
      } else {
        const point = this.points[feature.properties.i]
        const marker = L.marker([lat, lng], { icon: facilityPin(point[3], point[4], point[5], STATUS_COLORS) })
        marker.on("click", () => this.openPoint(point))
        this.layer.addLayer(marker)
      }
    }
  }

  // A cluster zooms in to split; facilities sharing one spot open as a list instead.
  openCluster(feature, latlng) {
    const zoom = this.index.getClusterExpansionZoom(feature.properties.cluster_id)
    if (zoom <= MAX_ZOOM) { this.map.setView(latlng, zoom); return }
    const points = this.index.getLeaves(feature.properties.cluster_id, 50).map((leaf) => this.points[leaf.properties.i])
    const root = document.createElement("div")
    root.className = "map-popup"
    const list = document.createElement("ul")
    list.className = "map-popup-list"
    for (const point of points) {
      const item = document.createElement("li")
      item.append(this.facilityLink(point[0]))
      list.append(item)
    }
    root.append(list)
    window.L.popup(popupOptions(this.map, { maxHeight: 320 })).setLatLng(latlng).setContent(root).openOn(this.map)
    this.fillDetails(points.map(([id]) => id), root)
  }

  // Popups belong to the map, not the dots, so they stay open while the clusters redraw.
  openPoint(point) {
    const [id, lat, lng] = point
    this.selected = id
    this.updateUrl()
    const popup = window.L.popup(popupOptions(this.map, { offset: [0, -4] })).setLatLng([lat, lng]).setContent(this.popup(point))
    popup.on("remove", () => { if (this.selected === id) { this.selected = null; this.updateUrl() } })
    popup.openOn(this.map)
  }

  facilityLink(id) {
    const link = document.createElement("a")
    link.href = `${this.showUrlValue}/${id}`
    link.dataset.facilityId = id
    link.dataset.field = "name"
    link.textContent = this.details.get(id)?.[0] || t("facility_map.facility")
    return link
  }

  popup(point) {
    const [id, , , type, status, approximate] = point
    const root = document.createElement("div")
    root.className = "map-popup"
    const title = document.createElement("strong")
    title.append(this.facilityLink(id))
    const details = document.createElement("div")
    details.dataset.facilityId = id
    details.dataset.field = "summary"
    details.dataset.summary = [this.types?.[type], this.statuses?.[status]].filter(Boolean).join(" · ")
    details.textContent = details.dataset.summary
    root.append(title, details)
    if (approximate) {
      const note = document.createElement("div")
      note.className = "map-popup-note"
      note.textContent = t("facility_map.approximate")
      root.append(note)
    }
    this.fillDetails([id], root)
    return root
  }

  // Names, cities and states, fetched in batches and kept for the visit.
  async loadDetails(ids) {
    const missing = [...new Set(ids)].filter((id) => !this.details.has(id))
    for (let start = 0; start < missing.length; start += DETAILS_BATCH) {
      const batch = missing.slice(start, start + DETAILS_BATCH)
      try {
        const response = await fetch(`${this.detailsUrlValue}?ids=${batch.join(",")}`, { headers: { Accept: "application/json" } })
        if (!response.ok) return
        for (const [id, values] of Object.entries(await response.json())) this.details.set(Number(id), values)
      } catch {
        return
      }
    }
  }

  async fillDetails(ids, container) {
    await this.loadDetails(ids)
    for (const element of container.querySelectorAll("[data-facility-id]")) {
      const values = this.details.get(Number(element.dataset.facilityId))
      if (!values) continue
      const [name, town, state] = values
      const place = [town, state].filter(Boolean).join(", ")
      if (element.dataset.field === "name") element.textContent = name || t("facility_map.facility")
      else if (element.dataset.field === "summary") element.textContent = [element.dataset.summary, place].filter(Boolean).join(" · ")
      else if (element.dataset.field === "meta") element.textContent = [element.dataset.type, place, element.dataset.distance].filter(Boolean).join(" · ")
    }
  }

  // Nearest first; "Show more" reaches the rest of the facilities in view (bug bash 261011-108).
  renderList({ more = false, keep = false } = {}) {
    if (!this.points) return
    const limit = this.listLimit || LIST_SIZE
    this.listLimit = more ? limit + LIST_SIZE : keep ? limit : LIST_SIZE
    const bounds = this.map.getBounds()
    const center = this.origin || this.map.getCenter()
    const inView = this.points
      .filter(([, lat, lng]) => bounds.contains([lat, lng]))
      .map((point) => [point, this.map.distance(center, [point[1], point[2]])])
      .sort((a, b) => a[1] - b[1])
    const nearest = inView.slice(0, this.listLimit)
    this.listTarget.replaceChildren(...nearest.map(([point, meters]) => this.listItem(point, meters)))
    if (!nearest.length) {
      const empty = document.createElement("li")
      empty.className = "map-result-empty"
      empty.textContent = t("facility_map.empty")
      this.listTarget.append(empty)
    } else if (inView.length > nearest.length) {
      const item = document.createElement("li")
      item.className = "map-result-more"
      const count = document.createElement("span")
      count.textContent = t("facility_map.showing_of", { shown: nearest.length.toLocaleString(LANG), total: inView.length.toLocaleString(LANG) })
      const button = document.createElement("button")
      button.type = "button"
      button.className = "btn btn-secondary btn-small"
      button.textContent = t("facility_map.show_more", { count: Math.min(LIST_SIZE, inView.length - nearest.length) })
      button.addEventListener("click", () => this.renderList({ more: true }))
      item.append(count, button)
      this.listTarget.append(item)
    }
    this.fillDetails(nearest.map(([point]) => point[0]), this.listTarget)
  }

  listItem(point, meters) {
    const [id, , , type, status] = point
    const item = document.createElement("li")
    const button = document.createElement("button")
    button.type = "button"
    button.className = "map-result"
    const dot = document.createElement("span")
    dot.className = "map-result-dot"
    dot.style.backgroundColor = STATUS_COLORS[status] || STATUS_COLORS[0]
    const title = document.createElement("span")
    title.className = "map-result-name"
    title.dataset.facilityId = id
    title.dataset.field = "name"
    title.textContent = this.details.get(id)?.[0] || "…"
    const meta = document.createElement("span")
    meta.className = "map-result-meta"
    meta.dataset.facilityId = id
    meta.dataset.field = "meta"
    meta.dataset.type = this.types?.[type] || ""
    const amount = METRIC ? meters / 1000 : meters / 1609.344
    const digits = amount < 10 ? 1 : 0
    meta.dataset.distance = t(METRIC ? "facility_map.km" : "facility_map.miles", { distance: amount.toLocaleString(LANG, { minimumFractionDigits: digits, maximumFractionDigits: digits }) })
    meta.textContent = [meta.dataset.type, meta.dataset.distance].filter(Boolean).join(" · ")
    button.append(dot, title, meta)
    button.addEventListener("click", () => this.focusMarker(id))
    const link = document.createElement("a")
    link.href = `${this.showUrlValue}/${id}`
    link.className = "map-result-link"
    link.textContent = t("facility_map.details")
    item.append(button, link)
    return item
  }

  // Shows one facility: zooms to street level unless the view is shared or already close.
  focusMarker(id, { move = true } = {}) {
    const point = this.pointsById?.get(id)
    if (!point) return
    if (move) this.map.setView([point[1], point[2]], Math.max(this.map.getZoom(), 16))
    this.openPoint(point)
  }

  async locate(event) {
    const move = event?.move ?? true
    if (event instanceof Event) event.preventDefault()
    const query = this.placeTarget.value.trim()
    if (!query) return
    this.updateUrl()
    this.statusTarget.textContent = t("facility_map.finding_place")
    try {
      const placeParams = new URLSearchParams({ q: query })
      if (this.country && this.country !== "ALL") placeParams.set("country", this.country)
      const response = await fetch(`${this.locateUrlValue}?${placeParams}`, { headers: { Accept: "application/json" } })
      const data = await response.json()
      if (!response.ok) throw new Error(data.error || t("facility_map.place_not_found"))
      this.setOrigin([data.lat, data.lng], data.zoom || 12, data.label, move)
    } catch (error) {
      this.statusTarget.textContent = error.message
    }
  }

  useMyLocation() {
    if (!navigator.geolocation) { this.statusTarget.textContent = t("facility_map.location_unavailable"); return }
    this.statusTarget.textContent = t("facility_map.finding_location")
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => {
        this.setOrigin([coords.latitude, coords.longitude], 12, t("facility_map.your_location"))
        this.describeLocation(coords.latitude, coords.longitude)
      },
      () => { this.statusTarget.textContent = t("facility_map.permission_denied") },
      { enableHighAccuracy: false, timeout: 10000, maximumAge: 300000 }
    )
  }

  // Fills in the city and country picker for the visitor's own position.
  async describeLocation(lat, lng) {
    try {
      const response = await fetch(`${this.reverseUrlValue}?${new URLSearchParams({ lat, lng })}`, { headers: { Accept: "application/json" } })
      if (!response.ok) return
      const place = await response.json()
      if (place.country && this.hasCountryTarget && [...this.countryTarget.options].some((option) => option.value === place.country)) {
        this.countryTarget.value = place.country
      }
      if (place.label) {
        this.placeTarget.value = place.label
        this.statusTarget.textContent = t("facility_map.nearest_your_location", { place: place.label })
      }
      this.updateUrl()
    } catch {
      // The map already shows the position; the city name is a convenience.
    }
  }

  setOrigin(latlng, zoom, label, move = true) {
    const L = window.L
    this.origin = L.latLng(latlng)
    this.originMarker?.remove()
    this.originMarker = L.circleMarker(this.origin, { radius: 9, weight: 3, color: "#17665b", fillColor: "#ffffff", fillOpacity: 1 })
      .bindTooltip(label || t("facility_map.selected_place")).addTo(this.map)
    if (move) this.map.setView(this.origin, zoom)
    this.statusTarget.textContent = label ? t("facility_map.nearest_to", { place: label }) : t("facility_map.nearest_selected")
  }

  searchParams() {
    const params = new URLSearchParams({ q: this.queryTarget.value.trim(), type: this.typeTarget.value, closed: this.hasClosedTarget && this.closedTarget.checked ? "1" : "0", close: this.hasCloseTarget && this.closeTarget.checked ? "1" : "0" })
    if (this.campaignValue) params.set("campaign", this.campaignValue)
    // Filters carried over from a list ("View on map").
    if (this.stateValue) params.set("state", this.stateValue)
    if (this.townValue) params.set("town", this.townValue)
    if (this.itemValue) params.set("item", this.itemValue)
    // The Availability/Needs list's category and available/needed choice (bug bash 261016-030).
    if (this.categoryValue) params.set("category", this.categoryValue)
    if (this.kindValue) params.set("kind", this.kindValue)
    return params
  }

  // A new search adds a history entry (push); moving the map or opening a popup updates the current one.
  updateUrl({ push = false } = {}) {
    const params = this.searchParams()
    if (this.placeTarget.value.trim()) params.set("near", this.placeTarget.value.trim())
    if (this.hasCountryTarget) params.set("country", this.country)
    for (const [key, value] of [...params]) if (!value || ((key === "closed" || key === "close") && value === "0")) params.delete(key)
    // "View list" shows the same filters as a list.
    if (this.hasListLinkTarget) {
      const link = new URL(this.listLinkTarget.href)
      link.search = params.toString()
      this.listLinkTarget.href = link.toString()
    }
    if (this.map) {
      const center = this.map.getCenter().wrap()
      params.set("lat", center.lat.toFixed(5))
      params.set("lng", center.lng.toFixed(5))
      params.set("zoom", Math.round(this.map.getZoom() * 100) / 100)
    }
    if (this.selected) params.set("facility", this.selected)
    const query = params.toString()
    const target = query ? `${location.pathname}?${query}` : location.pathname
    if (push && target !== `${location.pathname}${location.search}`) history.pushState(null, "", target)
    else history.replaceState(null, "", target)
  }
}
