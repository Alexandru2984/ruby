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
    } else if (event.key === "?") {
      event.preventDefault()
      this.show()
    }
  }

  show() { if (this.hasHelpTarget && !this.helpTarget.open) this.helpTarget.showModal() }
  close() { this.helpTarget.close() }
}
