// Folds long text behind a "more" button on narrow screens, or on every screen with
// data-fold-media-value="all"; browsers without JavaScript show all of it.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["content", "button"]
  static values = { media: { type: String, default: "(max-width: 960px)" } }

  connect() {
    if (!window.matchMedia(this.mediaValue).matches) return
    this.element.classList.add("is-folded")
    // Only fold when a good part is hidden; a few lines more are not worth a click.
    if (this.contentTarget.scrollHeight <= this.contentTarget.clientHeight * 1.5) {
      this.element.classList.remove("is-folded")
      return
    }
    this.buttonTarget.hidden = false
  }

  expand() {
    this.element.classList.remove("is-folded")
    this.buttonTarget.setAttribute("aria-expanded", "true")
    this.buttonTarget.hidden = true
    this.contentTarget.setAttribute("tabindex", "-1")
    this.contentTarget.focus({ preventScroll: true })
  }
}
