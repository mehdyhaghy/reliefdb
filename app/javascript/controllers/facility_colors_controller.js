// Admin › Facility colors and icons: the preview cell follows the chosen color and icon.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { icons: Object }

  color(event) {
    event.target.closest("tr").querySelector(".facility-color-preview").style.backgroundColor = event.target.value
  }

  icon(event) {
    event.target.closest("tr").querySelector(".facility-color-preview-icon").innerHTML = this.iconsValue[event.target.value] || ""
  }
}
