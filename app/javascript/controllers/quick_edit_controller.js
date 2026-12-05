// Quantity editor: arrow keys move between fields in a column, pallet counts convert
// to quantities and back, and the header checkbox selects every row for removal.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  move(event) {
    if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return
    const fields = [...this.element.querySelectorAll(`[data-column="${event.target.dataset.column}"]`)]
    const next = fields[fields.indexOf(event.target) + (event.key === "ArrowDown" ? 1 : -1)]
    if (!next) return
    event.preventDefault()
    next.focus()
    next.select()
  }

  fromQuantity(event) {
    const perPallet = Number(event.target.dataset.perPallet)
    const pallets = document.getElementById(event.target.dataset.palletField)
    if (perPallet > 0 && pallets) pallets.value = event.target.value === "" ? "" : Number(event.target.value) / perPallet
  }

  fromPallets(event) {
    const quantity = document.getElementById(event.target.dataset.qtyField)
    if (quantity) quantity.value = event.target.value === "" ? "" : Math.round(Number(event.target.value) * Number(event.target.dataset.perPallet))
  }

  toggleAll(event) {
    this.element.querySelectorAll(`.remove-${event.target.dataset.group}`).forEach((box) => { box.checked = event.target.checked })
  }
}
