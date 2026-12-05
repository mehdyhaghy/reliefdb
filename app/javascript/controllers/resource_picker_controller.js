// Appends the selected common resource to the facility's resources text.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  add() {
    const select = document.getElementById("selectresource")
    const text = document.getElementById("shelter_txt_resources")
    if (!select?.value || !text) return
    text.value = text.value && !text.value.endsWith("\n") ? `${text.value}\n${select.value}\n` : `${text.value}${select.value}\n`
    text.focus()
  }
}
