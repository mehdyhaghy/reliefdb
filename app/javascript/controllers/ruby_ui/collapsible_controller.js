// RubyUI Collapsible, with accessible disclosure state and optional lazy content.
// https://www.rubyui.com/docs/collapsible
import { Controller } from "@hotwired/stimulus"
import { t } from "ui_strings"

export default class extends Controller {
  static targets = ["content", "trigger"]
  static values = { open: Boolean, src: String }

  connect() { this.sync() }
  toggle() { this.openValue = !this.openValue }
  openValueChanged() { this.sync() }

  sync() {
    if (!this.hasContentTarget || !this.hasTriggerTarget) return
    this.contentTarget.hidden = !this.openValue
    this.triggerTarget.setAttribute("aria-expanded", String(this.openValue))
    if (this.openValue) this.load()
  }

  async load() {
    if (!this.hasSrcValue || this.contentTarget.dataset.loaded === "true" || this.loading) return
    this.loading = true
    this.contentTarget.setAttribute("aria-busy", "true")
    try {
      const response = await fetch(this.srcValue, {headers: {"X-Requested-With": "XMLHttpRequest"}})
      if (!response.ok) throw new Error("Could not load category")
      this.contentTarget.innerHTML = await response.text()
      this.contentTarget.dataset.loaded = "true"
    } catch (_) {
      this.contentTarget.replaceChildren()
      const message = document.createElement("p")
      message.textContent = `${t("collapsible.load_failed")} `
      const retry = document.createElement("button")
      retry.type = "button"; retry.className = "btn btn-secondary"; retry.textContent = t("collapsible.try_again")
      retry.addEventListener("click", () => this.load())
      message.append(retry); this.contentTarget.append(message)
    } finally {
      this.loading = false
      this.contentTarget.removeAttribute("aria-busy")
    }
  }
}
