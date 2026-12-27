// Console Forge installée sur l'écran d'accueil : la page et les icônes restent en cache,
// les données passent toujours par le réseau (jamais mises en cache).
const CACHE = "forge-console-v1";
const COQUILLE = ["./", "./index.html", "./manifest.webmanifest", "./icones/logo.svg", "./icones/icone-192.png", "./icones/icone-512.png", "./favicon.ico"];
self.addEventListener("install", (e) => { e.waitUntil(caches.open(CACHE).then((c) => c.addAll(COQUILLE))); self.skipWaiting(); });
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== CACHE).map((k) => caches.delete(k)))));
  self.clients.claim();
});
self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== "GET" || url.origin !== location.origin) return;
  // Réseau d'abord (toujours la dernière version), cache si hors ligne.
  e.respondWith(fetch(e.request).then((r) => {
    const copie = r.clone();
    if (r.ok) caches.open(CACHE).then((c) => c.put(e.request, copie));
    return r;
  }).catch(() => caches.match(e.request).then((r) => r || caches.match("./index.html"))));
});
