// Turbo only shows `data-turbo-confirm` dialogs for submissions it handles.
// Sensitive pages disable Turbo Drive (so secrets never enter its cache), so
// keep the same confirmation for destructive forms submitted natively.
const turboDisabled = (element) =>
  element?.closest("[data-turbo]")?.getAttribute("data-turbo") === "false"

document.addEventListener("submit", (event) => {
  const form = event.target
  const submitter = event.submitter
  const message = submitter?.getAttribute("data-turbo-confirm") || form.getAttribute("data-turbo-confirm")
  if (!message || !(turboDisabled(submitter) || turboDisabled(form))) return

  if (!window.confirm(message)) {
    event.preventDefault()
    event.stopImmediatePropagation()
  }
}, true)
