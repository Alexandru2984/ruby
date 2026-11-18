import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["help"]
  static values = { newUrl: String }

  keydown(event) {
    if (!this.hasHelpTarget || event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey || event.repeat) return
    if (event.target.isContentEditable || event.target.closest("input, textarea, select, [contenteditable]")) return
    if (this.helpTarget.open) return
    if (event.key === "/") {
      const search = document.querySelector("[data-shortcut-search]")
      if (search) { event.preventDefault(); search.focus() }
    } else if (event.key.toLowerCase() === "n") {
      event.preventDefault()
      if (document.body.dataset.turbo === "false") window.location.assign(this.newUrlValue)
      else window.Turbo.visit(this.newUrlValue)
    } else if (event.key === "j" || event.key === "k") {
      this.move(event, event.key === "j" ? 1 : -1)
    } else if (event.key === "?") {
      event.preventDefault()
      this.show()
    }
  }

  // j/k focus the next/previous bookmark title; Enter then opens it.
  move(event, step) {
    const cards = [...document.querySelectorAll(".bookmark-card")]
    if (!cards.length) return
    event.preventDefault()
    const current = cards.findIndex(card => card.contains(document.activeElement))
    const next = current === -1 ? (step > 0 ? 0 : cards.length - 1) : Math.min(Math.max(current + step, 0), cards.length - 1)
    cards[next].querySelector("h2 a")?.focus({ preventScroll: true })
    cards[next].scrollIntoView({ block: "nearest", behavior: "smooth" })
  }

  show() { if (this.hasHelpTarget && !this.helpTarget.open) this.helpTarget.showModal() }
  close() { this.helpTarget.close() }
}
