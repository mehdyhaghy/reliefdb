// One checkbox ticks or clears every box in the list (bug bash 261204-003).
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["box"]

  toggle(event) {
    this.boxTargets.forEach((box) => { box.checked = event.target.checked })
  }
}
