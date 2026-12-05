// Multi-select item filter. Applying reloads the page with item_ids taken from the
// checked boxes, keeping whatever grid filters are currently in the address bar.
// Keyboard: Enter/Space on the summary opens it, Escape closes it and returns focus,
// Enter in the search box applies (selecting the only match when one item is left).
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["disclosure", "summary", "search", "option", "group", "empty"]

  connect() {
    this.outside = (event) => {
      if (this.disclosureTarget.open && !this.disclosureTarget.contains(event.target)) this.disclosureTarget.open = false
    }
    document.addEventListener("click", this.outside)
  }

  disconnect() {
    document.removeEventListener("click", this.outside)
  }

  escape(event) {
    if (event.key !== "Escape" || !this.disclosureTarget.open) return
    event.preventDefault()
    this.disclosureTarget.open = false
    this.summaryTarget.focus()
  }

  filter() {
    const term = this.searchTarget.value.trim().toLowerCase()
    this.optionTargets.forEach((option) => { option.hidden = Boolean(term) && !option.dataset.search.includes(term) })
    this.groupTargets.forEach((group) => {
      group.hidden = [...group.querySelectorAll("[data-item-filter-target=option]")].every((option) => option.hidden)
    })
    this.emptyTarget.hidden = this.optionTargets.some((option) => !option.hidden)
  }

  searchEnter(event) {
    event.preventDefault()
    const visible = this.optionTargets.filter((option) => !option.hidden)
    if (visible.length === 1) visible[0].querySelector("input").checked = true
    this.navigate(this.checkedIds())
  }

  apply(event) {
    event.preventDefault()
    this.navigate(this.checkedIds())
  }

  clear(event) {
    event.preventDefault()
    this.navigate([])
  }

  remove(event) {
    event.preventDefault()
    const removed = event.currentTarget.dataset.itemId
    this.navigate(this.currentIds().filter((id) => id !== removed))
  }

  checkedIds() {
    return this.optionTargets.map((option) => option.querySelector("input")).filter((box) => box.checked).map((box) => box.value)
  }

  currentIds() {
    return new URL(window.location.href).searchParams.getAll("item_ids[]")
  }

  navigate(ids) {
    const url = new URL(window.location.href)
    url.searchParams.delete("item_ids[]")
    url.searchParams.delete("item_ids")
    url.searchParams.delete("page")
    for (const id of ids) url.searchParams.append("item_ids[]", id)
    window.location.assign(url.toString())
  }
}
