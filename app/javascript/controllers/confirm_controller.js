// Asks for confirmation before a destructive button submits its form.
import { Controller } from "@hotwired/stimulus"
import { t } from "ui_strings"

export default class extends Controller {
  static values = { message: String }

  ask(event) {
    if (!window.confirm(this.messageValue || t("confirm.default"))) event.preventDefault()
  }
}
