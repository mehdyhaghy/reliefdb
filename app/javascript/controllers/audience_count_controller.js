// The number of people an announcement will reach, updated as the audience choices change, and
// the "Show who" link kept on the same choices.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["count", "who"]
  static values = { url: String, whoUrl: String }

  // The audience fields as query parameters (audience[role]=…&audience[places][]=…).
  query() {
    const query = new URLSearchParams()
    this.element.querySelectorAll("select[name^='announcement[audience]'], input[type=checkbox][name^='announcement[audience]']:checked").forEach((field) => {
      query.append(field.name.replace(/^announcement\[audience\]/, "audience"), field.value)
    })
    return query
  }

  async update() {
    const query = this.query()
    if (this.hasWhoTarget) this.whoTarget.href = `${this.whoUrlValue}?${query}`
    try {
      const response = await fetch(`${this.urlValue}?${query}`, { headers: { Accept: "application/json" } })
      if (!response.ok) return
      const { count } = await response.json()
      this.countTarget.textContent = count.toLocaleString(document.documentElement.lang || "en")
    } catch (_) {}
  }
}
