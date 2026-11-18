import { Controller } from "@hotwired/stimulus"

// Chrome/Edge fire beforeinstallprompt once per page load, possibly before
// the settings page controller connects, so keep the event at module level.
let deferredPrompt = null
window.addEventListener("beforeinstallprompt", (event) => {
  event.preventDefault()
  deferredPrompt = event
  document.dispatchEvent(new CustomEvent("bookmarks:installable"))
})

export default class extends Controller {
  static targets = ["button", "installed"]

  connect() {
    this.refresh = this.refresh.bind(this)
    document.addEventListener("bookmarks:installable", this.refresh)
    window.addEventListener("appinstalled", this.refresh)
    this.refresh()
  }

  disconnect() {
    document.removeEventListener("bookmarks:installable", this.refresh)
    window.removeEventListener("appinstalled", this.refresh)
  }

  async install() {
    if (!deferredPrompt) return
    deferredPrompt.prompt()
    await deferredPrompt.userChoice
    deferredPrompt = null
    this.refresh()
  }

  refresh() {
    const standalone = window.matchMedia("(display-mode: standalone)").matches
    this.buttonTarget.hidden = standalone || !deferredPrompt
    this.installedTarget.hidden = !standalone
  }
}
