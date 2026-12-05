// Checks once a minute whether new suggestions are waiting and shows the admin banner without a
// reload (bug bash 261017-012). Skips the check while the tab is hidden and runs it on return.
import { Controller } from "@hotwired/stimulus"

const EVERY = 60_000

export default class extends Controller {
  static values = { url: String }

  connect() {
    this.timer = setInterval(() => this.refresh(), EVERY)
    this.onVisible = () => { if (!document.hidden) this.refresh() }
    document.addEventListener("visibilitychange", this.onVisible)
  }

  disconnect() {
    clearInterval(this.timer)
    document.removeEventListener("visibilitychange", this.onVisible)
  }

  async refresh() {
    if (document.hidden) return
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "text/html" }, credentials: "same-origin" })
      if (!response.ok || response.redirected) return
      const html = await response.text()
      if (html.trim() !== this.element.innerHTML.trim()) this.element.innerHTML = html
    } catch (_) { /* offline: try again next time */ }
  }
}
