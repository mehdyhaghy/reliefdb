// Sends its form as soon as a field changes, e.g. the "Include staff visits" box on Visitor stats.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  submit() { this.element.requestSubmit() }
}
