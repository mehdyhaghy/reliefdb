// Adds a show/hide toggle to every password field inside the controller element.
import { Controller } from "@hotwired/stimulus"
import { t } from "ui_strings"

// Tabler Icons (MIT): eye / eye-off
const ICONS = {
  show: '<path d="M10 12a2 2 0 1 0 4 0a2 2 0 0 0 -4 0" /> <path d="M21 12c-2.4 4 -5.4 6 -9 6c-3.6 0 -6.6 -2 -9 -6c2.4 -4 5.4 -6 9 -6c3.6 0 6.6 2 9 6" />',
  hide: '<path d="M10.585 10.587a2 2 0 0 0 2.829 2.828" /> <path d="M16.681 16.673a8.717 8.717 0 0 1 -4.681 1.327c-3.6 0 -6.6 -2 -9 -6c1.272 -2.12 2.712 -3.678 4.32 -4.674m2.86 -1.146a9.055 9.055 0 0 1 1.82 -.18c3.6 0 6.6 2 9 6c-.666 1.11 -1.379 2.067 -2.138 2.87" /> <path d="M3 3l18 18" />'
}
const svg = (paths) => `<svg xmlns="http://www.w3.org/2000/svg" class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">${paths}</svg>`

export default class extends Controller {
  connect() {
    for (const input of this.element.querySelectorAll("input[type=password]")) this.enhance(input)
  }

  enhance(input) {
    if (input.closest(".password-field")) return
    const wrapper = document.createElement("span")
    wrapper.className = "password-field"
    input.parentNode.insertBefore(wrapper, input)
    wrapper.appendChild(input)

    const button = document.createElement("button")
    button.type = "button"
    button.className = "password-toggle"
    this.update(button, input, false)
    button.addEventListener("click", () => {
      const show = input.type === "password"
      input.type = show ? "text" : "password"
      this.update(button, input, show)
      input.focus()
    })
    // Never submit a password field while it is shown as text.
    input.form?.addEventListener("submit", () => {
      input.type = "password"
      this.update(button, input, false)
    })
    wrapper.appendChild(button)
  }

  update(button, input, shown) {
    button.setAttribute("aria-pressed", String(shown))
    const label = shown ? t("password.hide") : t("password.show")
    button.setAttribute("aria-label", label)
    button.title = label
    button.innerHTML = svg(shown ? ICONS.hide : ICONS.show)
    if (input.id) button.setAttribute("aria-controls", input.id)
  }
}
