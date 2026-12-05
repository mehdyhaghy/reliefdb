import { Controller } from "@hotwired/stimulus"

// Site settings › Theme: picking a website theme shows it on this page right away (saving applies it
// for everyone); picking an email theme points the "Preview email" link at it.
export default class extends Controller {
  static targets = ["emailLink"]

  page(event) {
    document.documentElement.dataset.theme = event.target.value
  }

  email(event) {
    if (!this.hasEmailLinkTarget) return
    const url = new URL(this.emailLinkTarget.href)
    url.searchParams.set("theme", event.target.value)
    this.emailLinkTarget.href = url.toString()
  }
}
