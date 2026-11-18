import { Controller } from "@hotwired/stimulus"

// Ctrl/Cmd+K palette: the input keeps focus; arrows move the active option
// (aria-activedescendant) and Enter activates it.
export default class extends Controller {
  static targets = ["dialog", "input", "list", "option"]
  static values = { url: String }

  connect() { this.active = -1 }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
  }

  shortcut(event) {
    if (event.key.toLowerCase() !== "k" || !(event.metaKey || event.ctrlKey) || event.altKey || event.shiftKey) return
    event.preventDefault()
    this.dialogTarget.open ? this.close() : this.open()
  }

  open() {
    if (this.dialogTarget.open) return
    this.dialogTarget.showModal()
    this.inputTarget.value = ""
    this.inputTarget.focus()
    this.load()
  }

  close() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  search() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.load(), 120)
  }

  async load() {
    this.request?.abort()
    this.request = new AbortController()
    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set("q", this.inputTarget.value.trim())
    try {
      const response = await fetch(url, { headers: { Accept: "text/html" }, signal: this.request.signal })
      if (!response.ok) return
      this.listTarget.innerHTML = await response.text()
      this.select(this.optionTargets.length ? 0 : -1)
    } catch (error) {
      if (error.name !== "AbortError") this.listTarget.innerHTML = ""
    }
  }

  navigate(event) {
    const count = this.optionTargets.length
    if (event.key === "ArrowDown" && count) {
      event.preventDefault()
      this.select((this.active + 1) % count)
    } else if (event.key === "ArrowUp" && count) {
      event.preventDefault()
      this.select((this.active - 1 + count) % count)
    } else if (event.key === "Escape") {
      event.preventDefault()
      this.close()
    } else if (event.key === "Enter" && this.active >= 0) {
      event.preventDefault()
      this.optionTargets[this.active].querySelector("a")?.click()
      this.close()
    }
  }

  hover(event) {
    const index = this.optionTargets.indexOf(event.target.closest("[data-palette-target='option']"))
    if (index >= 0) this.select(index)
  }

  select(index) {
    this.active = index
    this.optionTargets.forEach((option, position) => option.setAttribute("aria-selected", position === index))
    const current = this.optionTargets[index]
    if (current) {
      this.inputTarget.setAttribute("aria-activedescendant", current.id)
      current.scrollIntoView({ block: "nearest" })
    } else {
      this.inputTarget.removeAttribute("aria-activedescendant")
    }
  }
}
