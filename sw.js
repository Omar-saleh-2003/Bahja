/* متابع عمر — النسخة ٢: service worker بسيط.
   الهدف: لو مفيش إنترنت، الصفحة تورّي رسالة واضحة مع زرار "جرب تاني"
   بدل شاشة فاضية. البيانات نفسها بتيجي من Firebase وبتتزامن لما الشبكة ترجع. */

const CACHE_NAME = 'akp-v2-shell-v1';
const OFFLINE_URL = './offline.html';
const PRECACHE = [
  './',
  './index.html',
  './manifest.json',
  './firebase-config.js',
  './offline.html',
  './icon-192.png',
  './icon-512.png',
  './maskable-512.png',
];

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then((cache) => cache.addAll(PRECACHE))
      .catch(() => undefined)
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE_NAME).map((key) => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request).catch(() =>
        caches.match(OFFLINE_URL, { ignoreSearch: true }).then((cached) => cached || Response.error())
      )
    );
    return;
  }

  event.respondWith(
    caches.match(request).then(
      (cached) =>
        cached ||
        fetch(request)
          .then((response) => {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(request, copy)).catch(() => undefined);
            return response;
          })
          .catch(() => Response.error())
    )
  );
});
