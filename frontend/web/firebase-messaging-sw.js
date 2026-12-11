// Service worker stub so Firebase Cloud Messaging for Web loads a valid
// application/javascript worker script without falling back to index.html.
self.addEventListener('install', (event) => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});
