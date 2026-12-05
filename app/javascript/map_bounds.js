// The points a map should zoom to: all of them, less the few far from the rest. A handful of
// facilities with a wrong map spot (a Massachusetts pantry placed in Chicago) would otherwise
// zoom a state's map out to the whole country (bug bash 261011-20). The main group is the
// middle 80% of the points; anything within one and a half times its size around it is kept. Stray points
// stay on the map; they are only left out of the first view.
const CORE = 0.1
const MIN_POINTS = 20
const MIN_MARGIN = 0.5

export function mainPoints(points) {
  if (points.length < MIN_POINTS) return points
  const box = values => {
    const sorted = [...values].sort((a, b) => a - b)
    const cut = Math.floor(sorted.length * CORE)
    const low = sorted[cut]
    const high = sorted[sorted.length - 1 - cut]
    const margin = Math.max((high - low) * 1.5, MIN_MARGIN)
    return [low - margin, high + margin]
  }
  const [south, north] = box(points.map(([lat]) => lat))
  const [west, east] = box(points.map(([, lng]) => lng))
  const kept = points.filter(([lat, lng]) => lat >= south && lat <= north && lng >= west && lng <= east)
  return kept.length ? kept : points
}

// Keeps a map from zooming out past one world width, so a wide map shows the world once instead
// of side-by-side copies. The world is 256 × 2^zoom pixels wide, so the smallest zoom is
// log2(width / 256), recomputed whenever the map's box changes size. Needs a fractional zoomSnap.
export function fillWorldWidth(map) {
  const update = () => {
    const width = map.getSize().x
    if (width <= 0) return
    const zoom = Math.max(0, Math.log2(width / 256))
    // Zoom in at once around the same centre; an animated zoom racing the resize drifts the view.
    if (map._loaded && map.getZoom() < zoom) map.setView(map.getCenter(), zoom, { animate: false })
    map.setMinZoom(zoom)
  }
  update()
  map.on("resize", update)
  // Window resizes reach Leaflet on their own; the observer also catches the box changing alone.
  const observer = new ResizeObserver(() => map.invalidateSize())
  observer.observe(map.getContainer())
  map.on("unload", () => observer.disconnect())
}
