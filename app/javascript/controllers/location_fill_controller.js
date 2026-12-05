// "Fill from an existing location": copies State, Region, County and City from the chosen
// location into the form's fields, then resets the picker.
import { Controller } from "@hotwired/stimulus"

const FIELDS = ["state", "region", "parish", "town"]

export default class extends Controller {
  fill() {
    if (!this.element.value) return
    const values = JSON.parse(this.element.value)
    const form = this.element.form
    FIELDS.forEach((field, index) => {
      const input = form?.querySelector(`[name="shelter[${field}]"]`)
      if (input) input.value = values[index] || ""
    })
    this.element.selectedIndex = 0
  }
}
