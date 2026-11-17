import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle"]

  connect() {
    if (this.hasToggleTarget) this.toggleTarget.disabled = false
    try { this.element.dataset.density = localStorage.getItem("bookmarks-density") || "comfortable" } catch {}
    this.update()
  }

  toggle() {
    this.element.dataset.density = this.element.dataset.density === "compact" ? "comfortable" : "compact"
    try { localStorage.setItem("bookmarks-density", this.element.dataset.density) } catch {}
    this.update()
  }

  update() { if (this.hasToggleTarget) this.toggleTarget.setAttribute("aria-pressed", String(this.element.dataset.density === "compact")) }
}
