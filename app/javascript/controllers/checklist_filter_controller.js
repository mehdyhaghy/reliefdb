// Type-to-filter for long checkbox lists, ignoring case and accents; each word typed is matched
// on its own, in any order (bug bash 261124-001). Enter never submits the form:
// when one choice is left it ticks it and clears the box for the next (bug bash 261020-001).
// With a list of network names, a search for one says it is a network now and links to
// "Join campaign" (the old "Affiliation:" items, bug bash 261017-009).
import { Controller } from "@hotwired/stimulus"

const fold = (text) => text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()

export default class extends Controller {
  static targets = ["option", "hint", "status"]
  static values = { networks: Array, hint: String, hintUrl: String, hintLink: String }

  filter(event) {
    const term = fold(event.target.value.trim())
    const words = term.split(/\s+/)
    this.optionTargets.forEach((option) => {
      const name = fold(option.textContent)
      option.hidden = Boolean(term) && !words.every((word) => name.includes(word))
    })
    this.showNetwork(term)
  }

  pick(event) {
    event.preventDefault()
    const shown = this.optionTargets.filter((option) => !option.hidden)
    if (!event.target.value.trim() || shown.length !== 1) return
    const box = shown[0].querySelector("input[type=checkbox]")
    box.checked = true
    box.dispatchEvent(new Event("change", { bubbles: true }))
    if (this.hasStatusTarget) {
      this.statusTarget.textContent = this.statusTarget.dataset.template.replace("%{name}", shown[0].textContent.trim())
      this.statusTarget.hidden = false
    }
    event.target.value = ""
    event.target.dispatchEvent(new Event("input", { bubbles: true }))
  }

  showNetwork(term) {
    if (!this.hasHintTarget) return
    const name = term.length >= 3 ? this.networksValue.find((network) => fold(network).includes(term)) : null
    this.hintTarget.hidden = !name
    if (!name) return
    this.hintTarget.replaceChildren(this.hintValue.replace("%{name}", name))
    if (this.hintUrlValue) {
      const link = document.createElement("a")
      link.href = this.hintUrlValue
      link.textContent = this.hintLinkValue
      this.hintTarget.append(" ", link)
    }
  }
}
