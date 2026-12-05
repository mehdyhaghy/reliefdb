// Searchable item picker (ARIA combobox) over a plain <select>. The select stays in the
// form, hidden, and carries the chosen id; without JavaScript it is used as is.
import { Controller } from "@hotwired/stimulus"

const LIMIT = 50
const fold = (text) => text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase()
let uid = 0

export default class extends Controller {
  static targets = ["select"]
  static values = { placeholder: String, noMatch: String, count: String, more: String }

  connect() {
    const select = this.selectTarget
    this.items = Array.from(select.options)
      .filter((option) => option.value)
      .map((option) => ({ id: option.value, name: option.text, category: option.dataset.category || "", key: fold(option.text) }))
    const base = `item-picker-${++uid}`

    this.input = document.createElement("input")
    Object.assign(this.input, { type: "text", id: `${base}-input`, className: "input item-picker-input", placeholder: this.placeholderValue, autocomplete: "off", spellcheck: false })
    this.input.setAttribute("autocapitalize", "none")
    this.input.setAttribute("role", "combobox")
    this.input.setAttribute("aria-autocomplete", "list")
    this.input.setAttribute("aria-expanded", "false")
    this.input.setAttribute("aria-controls", `${base}-list`)

    this.list = document.createElement("ul")
    Object.assign(this.list, { id: `${base}-list`, className: "item-picker-list", hidden: true })
    this.list.setAttribute("role", "listbox")
    this.status = document.createElement("p")
    this.status.className = "item-picker-status small muted"
    this.status.setAttribute("aria-live", "polite")

    const label = this.element.querySelector(`label[for="${select.id}"]`)
    if (label) {
      label.htmlFor = this.input.id
      if (!label.id) label.id = `${base}-label`
      this.list.setAttribute("aria-labelledby", label.id)
    }
    this.input.value = select.selectedOptions[0]?.value ? select.selectedOptions[0].text : ""
    select.hidden = true
    select.tabIndex = -1
    this.box = document.createElement("div")
    this.box.className = "item-picker-box"
    this.box.append(this.input, this.status, this.list)
    select.after(this.box)

    this.listeners = [
      [this.input, "input", () => this.search(true)],
      [this.input, "focus", () => this.search(false)],
      [this.input, "click", () => this.search(false)],
      [this.input, "keydown", (event) => this.key(event)],
      [this.input, "blur", () => this.leave()],
      [this.list, "mousedown", (event) => event.preventDefault()],
      [this.list, "click", (event) => this.click(event)]
    ]
    this.listeners.forEach(([el, type, fn]) => { el.addEventListener(type, fn) })
  }

  disconnect() {
    this.listeners?.forEach(([el, type, fn]) => { el.removeEventListener(type, fn) })
    this.box?.remove()
    if (this.hasSelectTarget) this.selectTarget.hidden = false
  }

  // Matches anywhere in the name, ignoring case and accents; names starting with the
  // text come first, then words starting with it, then the rest (alphabetical within).
  // Names holding every typed word, in any order, come last (bug bash 261124-001).
  matches(text) {
    const term = fold(text.trim())
    if (!term) return this.items
    const parts = term.split(/\s+/)
    const starts = []
    const words = []
    const rest = []
    const anyOrder = []
    for (const item of this.items) {
      const at = item.key.indexOf(term)
      if (at === 0) starts.push(item)
      else if (at > 0 && /[^a-z0-9]/.test(item.key[at - 1])) words.push(item)
      else if (at > 0) rest.push(item)
      else if (parts.length > 1 && parts.every((part) => item.key.includes(part))) anyOrder.push(item)
    }
    return starts.concat(words, rest, anyOrder)
  }

  search(typed) {
    const text = this.input.value
    const chosen = this.selectTarget.selectedOptions[0]
    // Opening on a chosen item lists everything rather than just that one name.
    const found = !typed && chosen?.value && chosen.text === text ? this.items : this.matches(text)
    this.shown = found.slice(0, LIMIT)
    this.list.replaceChildren(...this.shown.map((item, index) => this.option(item, index)))
    if (found.length === 0) this.status.textContent = this.noMatchValue
    else if (found.length > LIMIT) this.status.textContent = this.moreValue.replace("%{shown}", LIMIT).replace("%{count}", found.length)
    else this.status.textContent = this.countValue.replace("%{count}", found.length)
    this.open(this.shown.length > 0)
    this.activate(typed && text.trim() && this.shown.length ? 0 : -1)
  }

  option(item, index) {
    const li = document.createElement("li")
    li.id = `${this.list.id}-${index}`
    li.className = "item-picker-option"
    li.dataset.index = index
    li.setAttribute("role", "option")
    li.setAttribute("aria-selected", "false")
    if (item.id === this.selectTarget.value) li.classList.add("is-chosen")
    const name = document.createElement("span")
    name.textContent = item.name
    li.append(name)
    if (item.category) {
      const category = document.createElement("span")
      category.className = "item-picker-category"
      category.textContent = item.category
      li.append(" ", category)
    }
    return li
  }

  open(state) {
    this.list.hidden = !state
    this.input.setAttribute("aria-expanded", String(state))
    if (!state) this.activate(-1)
  }

  activate(index) {
    this.active = index
    Array.from(this.list.children).forEach((li, i) => { li.setAttribute("aria-selected", String(i === index)) })
    const li = this.list.children[index]
    if (li) {
      this.input.setAttribute("aria-activedescendant", li.id)
      li.scrollIntoView({ block: "nearest" })
    } else this.input.removeAttribute("aria-activedescendant")
  }

  key(event) {
    const opened = !this.list.hidden
    const count = this.shown?.length || 0
    switch (event.key) {
      case "ArrowDown":
        event.preventDefault()
        if (!opened) this.search(false)
        else if (count) this.activate((this.active + 1) % count)
        break
      case "ArrowUp":
        event.preventDefault()
        if (!opened) this.search(false)
        else if (count) this.activate(this.active <= 0 ? count - 1 : this.active - 1)
        break
      case "Enter":
        if (opened) {
          event.preventDefault()
          if (this.active >= 0) this.pick(this.shown[this.active])
        }
        break
      case "Escape":
        if (opened) {
          event.preventDefault()
          this.open(false)
        } else if (this.input.value) {
          event.preventDefault()
          this.restore()
        }
        break
    }
  }

  click(event) {
    const li = event.target.closest("[role=option]")
    if (li) this.pick(this.shown[Number(li.dataset.index)])
  }

  pick(item) {
    if (!item) return
    this.selectTarget.value = item.id
    this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.input.value = item.name
    this.status.textContent = ""
    this.open(false)
  }

  // Leaving the field keeps it consistent with the select: an exact name picks that
  // item, an empty field clears the choice, anything else goes back to the choice.
  leave() {
    this.open(false)
    const text = fold(this.input.value.trim())
    if (!text) {
      this.selectTarget.value = ""
      this.status.textContent = ""
      return
    }
    const exact = this.items.find((item) => item.key === text)
    if (exact) this.pick(exact)
    else this.restore()
  }

  restore() {
    const chosen = this.selectTarget.selectedOptions[0]
    this.input.value = chosen?.value ? chosen.text : ""
    this.status.textContent = ""
  }
}
