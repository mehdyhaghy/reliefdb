// Loads the Lexxy rich text editor (MIT, vendor/javascript/lexxy.js) only on pages that use it.
// File and image uploads are off: the app keeps no uploaded files.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  async connect() {
    const { configure } = await import("lexxy")
    configure({ default: { attachments: false } })
  }
}
