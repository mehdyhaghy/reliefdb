// The map lookup that runs after a facility is saved (bug bash 261019-009): asks the server every
// two seconds and reloads the page once it is done, which then shows the map with a green check,
// or the failure with "Try again".
import { Controller } from "@hotwired/stimulus"

const INTERVAL = 2000
const GIVE_UP = 3 * 60 * 1000

export default class extends Controller {
  static values = { url: String }

  connect() {
    this.started = Date.now()
    this.timer = setTimeout(() => this.poll(), INTERVAL)
  }

  disconnect() { clearTimeout(this.timer) }

  async poll() {
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" } })
      const { state } = await response.json()
      if (state !== "pending") return this.reload(state === "placed")
    } catch (_) { /* a dropped request: try again */ }
    if (Date.now() - this.started < GIVE_UP) this.timer = setTimeout(() => this.poll(), INTERVAL)
  }

  reload(placed) {
    const url = new URL(location.href)
    if (placed) url.searchParams.set("placed", "1")
    location.replace(url)
  }
}
