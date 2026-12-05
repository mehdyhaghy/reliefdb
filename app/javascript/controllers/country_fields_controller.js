// Facility form: the US state field (and Nationwide box) only for US facilities, or while no
// country is chosen yet; other countries use Region / Province. Without JavaScript both show.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["country", "usOnly"]

  connect() { this.toggle() }

  toggle() {
    const country = this.countryTarget.value
    const us = country === "" || country === "US"
    this.usOnlyTargets.forEach((field) => { field.hidden = !us })
  }
}
