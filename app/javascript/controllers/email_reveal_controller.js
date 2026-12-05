// Shows an email address only after a click, so page-scraping bots don't find it in the HTML.
// The address arrives reversed in data-email-reveal-address-value.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { address: String }

  reveal(event) {
    event.preventDefault()
    const address = [...this.addressValue].reverse().join("")
    const link = document.createElement("a")
    link.href = `mailto:${address}`
    link.textContent = address
    this.element.replaceChildren(link)
    link.focus()
  }
}
