// Bookmarks service worker. Private pages are never cached: navigations always
// go to the network, and only a static offline page (no user data) is stored.
const CACHE = "bookmarks-offline-v1"
const OFFLINE_URL = "/offline.html"

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.add(new Request(OFFLINE_URL, { cache: "reload" }))))
  self.skipWaiting()
})

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
      .then(() => self.clients.claim())
  )
})

self.addEventListener("fetch", (event) => {
  const request = event.request
  if (request.mode !== "navigate" || request.method !== "GET") return

  event.respondWith(fetch(request).catch(() => caches.match(OFFLINE_URL)))
})
