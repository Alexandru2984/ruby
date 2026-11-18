import { Controller } from "@hotwired/stimulus"

// Choosing a file asks the server for a dry run, shown above the Import
// button, which then names the number of bookmarks it will save. Nothing is
// written until the form itself is submitted; without JavaScript the form
// simply imports.
export default class extends Controller {
  static targets = ["file", "summary", "submit"]
  static values = { url: String }

  connect() {
    this.label = this.submitTarget.value
  }

  disconnect() {
    this.request?.abort()
  }

  async preview() {
    this.request?.abort()
    this.reset()
    const file = this.fileTarget.files[0]
    if (!file) return this.summaryTarget.replaceChildren()

    this.request = new AbortController()
    this.message("Checking the file…")
    const body = new FormData()
    body.append("file", file)
    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        body,
        headers: { Accept: "text/html", "X-CSRF-Token": this.csrfToken },
        credentials: "same-origin",
        signal: this.request.signal
      })
      // A redirect means the session ended; 5xx is unexpected. Either way the
      // plain form still works, so say so instead of showing another page.
      if (response.redirected || response.status >= 500) return this.message("Could not preview this file. You can still import it.")
      this.summaryTarget.innerHTML = await response.text()
      this.apply(Number(this.summaryTarget.querySelector("[data-import-count]")?.dataset.importCount))
    } catch (error) {
      if (error.name !== "AbortError") this.message("Could not preview this file. You can still import it.")
    }
  }

  apply(count) {
    if (!Number.isInteger(count) || count < 0) return
    this.submitTarget.disabled = count === 0
    if (count > 0) this.submitTarget.value = `Import ${count.toLocaleString()} ${count === 1 ? "bookmark" : "bookmarks"}`
  }

  reset() {
    this.submitTarget.value = this.label
    this.submitTarget.disabled = false
  }

  message(text) {
    const paragraph = document.createElement("p")
    paragraph.className = "mt-5 text-sm text-zinc-500 dark:text-zinc-400"
    paragraph.textContent = text
    this.summaryTarget.replaceChildren(paragraph)
  }

  get csrfToken() {
    return document.querySelector("meta[name='csrf-token']")?.content ?? ""
  }
}
