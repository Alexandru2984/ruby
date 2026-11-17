import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["select"]

  connect() {
    this.preference = "system"
    try { this.preference = localStorage.getItem("bookmarks-theme") || "system" } catch {}
    if (!["system", "light", "dark"].includes(this.preference)) this.preference = "system"
    this.selectTarget.value = this.preference
    this.selectTarget.disabled = false
    this.media = matchMedia("(prefers-color-scheme: dark)")
    this.onSystemChange = () => this.apply()
    this.media.addEventListener("change", this.onSystemChange)
    this.apply()
  }

  disconnect() { this.media?.removeEventListener("change", this.onSystemChange) }

  change() {
    this.preference = this.selectTarget.value
    try { localStorage.setItem("bookmarks-theme", this.preference) } catch {}
    this.apply()
  }

  apply() {
    document.documentElement.dataset.theme = this.preference === "dark" || (this.preference === "system" && this.media.matches) ? "dark" : "light"
  }
}
