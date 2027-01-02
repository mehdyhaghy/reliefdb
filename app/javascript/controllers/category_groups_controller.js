// "Add several items": the checkbox list as folded groups, one per category (bug bash 261011-51).
// An item can be in several categories, so a group holds copies (without a name, so they are not
// sent) of the boxes in the full list, and ticking either one ticks the other. A group is filled when
// it is first opened. Typing in the filter box shows the full list instead, each item once.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["filter", "groups", "list"]
  static values = { groups: Array, ticked: String }

  connect() {
    this.boxes = new Map([...this.listTarget.querySelectorAll("input[type=checkbox]")].map((box) => [Number(box.id.replace("items_", "")), box]))
    this.groups = this.groupsValue.map(([name, ids]) => this.build(name, ids))
    this.groupsTarget.replaceChildren(...this.groups.map((group) => group.details))
    this.onChange = (event) => this.change(event)
    this.element.addEventListener("change", this.onChange)
    // Going back to the page restores the ticks after this runs.
    this.onPageShow = () => this.refresh()
    window.addEventListener("pageshow", this.onPageShow)
    this.refresh()
    this.show()
  }

  disconnect() {
    this.element.removeEventListener("change", this.onChange)
    window.removeEventListener("pageshow", this.onPageShow)
  }

  show() {
    const typing = Boolean(this.filterTarget.value.trim())
    this.groupsTarget.hidden = typing
    this.listTarget.hidden = !typing
  }

  build(name, ids) {
    const details = document.createElement("details")
    const summary = document.createElement("summary")
    const count = document.createElement("span")
    const ticked = document.createElement("strong")
    count.className = "count-badge"
    count.textContent = ids.length.toLocaleString(document.documentElement.lang || "en")
    summary.append(name, " ", count, " ", ticked)
    details.append(summary)
    const group = { details, ids, ticked, copies: new Map() }
    details.addEventListener("toggle", () => { if (details.open && !group.copies.size) this.fill(group) })
    return group
  }

  fill(group) {
    const options = document.createElement("div")
    options.className = "choice-options"
    for (const id of group.ids) {
      const label = document.createElement("label")
      const copy = document.createElement("input")
      const text = document.createElement("span")
      label.className = "choice-label"
      copy.type = "checkbox"
      copy.autocomplete = "off"
      copy.dataset.item = id
      copy.checked = this.boxes.get(id).checked
      text.textContent = this.boxes.get(id).closest("label").textContent.trim()
      label.append(copy, " ", text)
      options.append(label)
      group.copies.set(id, copy)
    }
    group.details.append(options)
  }

  change(event) {
    const id = Number(event.target.dataset.item)
    if (id) this.boxes.get(id).checked = event.target.checked
    this.refresh()
  }

  refresh() {
    for (const group of this.groups) {
      const count = group.ids.filter((id) => this.boxes.get(id).checked).length
      group.ticked.textContent = count ? this.tickedValue.replace("%{count}", count) : ""
      for (const [id, copy] of group.copies) copy.checked = this.boxes.get(id).checked
    }
  }
}
