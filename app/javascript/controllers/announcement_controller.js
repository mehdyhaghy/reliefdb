// Lets a visitor hide the current announcement; a new message (new version) shows again.
// Remembering that is optional storage, so it is kept only after optional cookies are accepted.
// Works without storage (private mode, blocked site data): it just hides for this page view.
import { Controller } from "@hotwired/stimulus"

const KEY = "relief-dismissed-announcement"
const allowed = () => document.cookie.split("; ").includes("cookie_consent=accepted")

export default class extends Controller {
  static values = { version: String }

  connect() {
    try {
      if (!allowed()) window.localStorage.removeItem(KEY)
      else if (window.localStorage.getItem(KEY) === this.versionValue) this.element.hidden = true
    } catch (_) { /* storage unavailable: keep showing */ }
  }

  dismiss() {
    this.element.hidden = true
    try { if (allowed()) window.localStorage.setItem(KEY, this.versionValue) } catch (_) { /* ignore */ }
  }
}
