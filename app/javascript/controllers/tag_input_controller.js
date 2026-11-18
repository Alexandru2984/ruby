import { Controller } from "@hotwired/stimulus"

const LIMIT = 8
// Mirrors Tag's normalization on the server.
const normalize = (name) => name.trim().toLowerCase().replace(/ +/g, " ")

// Comma-separated tag field: suggests existing tags for the one being typed
// (a combobox with aria-activedescendant) and offers one-tap chips for the
// most used tags, which matters on phones where commas are awkward to type.
export default class extends Controller {
  static targets = ["input", "list", "chip"]
  static values = { tags: Array }

  connect() {
    this.active = -1
    this.syncChips()
  }

  get segments() {
    return this.inputTarget.value.split(",")
  }

  // Finished tags, i.e. everything before the segment being typed.
  get finished() {
    return this.segments.slice(0, -1).map(normalize).filter(Boolean)
  }

  get typing() {
    return normalize(this.segments.at(-1))
  }

  get entered() {
    return [...this.finished, this.typing].filter(Boolean)
  }

  update() {
    this.syncChips()
    const query = this.typing
    if (!query) return this.close()

    const taken = new Set(this.finished)
    const matches = this.tagsValue.filter((name) => name.includes(query) && !taken.has(name))
    matches.sort((a, b) => Number(b.startsWith(query)) - Number(a.startsWith(query)))
    const shown = matches.slice(0, LIMIT)
    if (!shown.length || (shown.length === 1 && shown[0] === query)) return this.close()
    this.render(shown, query)
  }

  render(names, query) {
    this.listTarget.replaceChildren(...names.map((name, index) => {
      const option = document.createElement("li")
      option.id = `tag-option-${index}`
      option.setAttribute("role", "option")
      option.setAttribute("aria-selected", "false")
      option.dataset.tag = name
      option.dataset.action = "mousedown->tag-input#pick"
      option.className = "tag-option"
      const at = name.indexOf(query)
      const mark = document.createElement("mark")
      mark.textContent = name.slice(at, at + query.length)
      option.append(name.slice(0, at), mark, name.slice(at + query.length))
      return option
    }))
    this.listTarget.hidden = false
    this.inputTarget.setAttribute("aria-expanded", "true")
    this.select(-1)
  }

  navigate(event) {
    if (this.listTarget.hidden) return
    const options = this.listTarget.children
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      // Positions cycle through the options and back to the plain input (-1).
      let next = this.active + (event.key === "ArrowDown" ? 1 : -1)
      if (next >= options.length) next = -1
      else if (next < -1) next = options.length - 1
      this.select(next)
    } else if ((event.key === "Enter" || event.key === "Tab") && this.active >= 0) {
      event.preventDefault()
      this.accept(options[this.active].dataset.tag)
    } else if (event.key === "Escape") {
      event.preventDefault()
      this.close()
    }
  }

  select(index) {
    const options = [...this.listTarget.children]
    this.active = index >= 0 && index < options.length ? index : -1
    options.forEach((option, i) => option.setAttribute("aria-selected", String(i === this.active)))
    if (this.active >= 0) {
      this.inputTarget.setAttribute("aria-activedescendant", options[this.active].id)
      options[this.active].scrollIntoView({ block: "nearest" })
    } else {
      this.inputTarget.removeAttribute("aria-activedescendant")
    }
  }

  // mousedown, so the input keeps focus and its blur does not close the list first.
  pick(event) {
    event.preventDefault()
    this.accept(event.currentTarget.dataset.tag)
  }

  accept(name) {
    this.write([...this.finished, name], true)
    this.close()
  }

  toggle(event) {
    const name = event.currentTarget.dataset.tag
    const tags = this.entered
    this.write(tags.includes(name) ? tags.filter((tag) => tag !== name) : [...tags, name], false)
    this.close()
  }

  write(tags, keepTyping) {
    const value = tags.join(", ")
    this.inputTarget.value = keepTyping && value ? `${value}, ` : value
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.syncChips()
    if (keepTyping) {
      this.inputTarget.focus()
      this.inputTarget.setSelectionRange(this.inputTarget.value.length, this.inputTarget.value.length)
    }
  }

  close() {
    if (this.listTarget.hidden) return
    this.listTarget.hidden = true
    this.listTarget.replaceChildren()
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.select(-1)
  }

  syncChips() {
    const entered = new Set(this.entered)
    this.chipTargets.forEach((chip) => chip.setAttribute("aria-pressed", String(entered.has(chip.dataset.tag))))
  }
}
