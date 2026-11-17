import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["checkbox", "bar", "count", "toggle"]

  initialize() { this.selectedIds = new Set() }
  connect() {
    if (this.hasToggleTarget) this.toggleTarget.disabled = false
    this.refresh()
  }

  checkboxTargetConnected(checkbox) {
    checkbox.checked = this.selectedIds.has(checkbox.value) || checkbox.checked
    queueMicrotask(() => this.refresh())
  }

  checkboxTargetDisconnected() { queueMicrotask(() => this.refresh()) }

  refresh() {
    if (!this.hasBarTarget) return
    const selected = this.checkboxTargets.filter((checkbox) => checkbox.checked)
    this.selectedIds = new Set(selected.map((checkbox) => checkbox.value))
    this.barTarget.hidden = selected.length === 0
    this.countTarget.textContent = selected.length
    if (this.hasToggleTarget) this.toggleTarget.disabled = this.checkboxTargets.length === 0
    if (this.hasToggleTarget) this.toggleTarget.setAttribute("aria-pressed", String(this.checkboxTargets.length > 0 && selected.length === this.checkboxTargets.length))
  }

  toggleAll() {
    const select = this.checkboxTargets.some((checkbox) => !checkbox.checked)
    this.checkboxTargets.forEach((checkbox) => { checkbox.checked = select })
    this.refresh()
  }

  clear() {
    this.checkboxTargets.forEach((checkbox) => { checkbox.checked = false })
    this.refresh()
  }
}
