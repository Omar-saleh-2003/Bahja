/* متابع عمر — النسخة ٢: service worker.
   الهدف: التطبيق يفتح من غير إنترنت بعد أول فتحة، ويعرض بيانات المستخدم
   من الكاش المحلي (Firestore persistence + كاش التطبيق نفسه).

   استراتيجية الكاش:
   - ملفات التطبيق (index.html, firebase-config.js, manifest, offline.html, الأيقونات):
     cache-first مع تحديث في الخلفية، فالصفحة تفتح فورًا حتى بدون شبكة.
   - سكربتات Firebase SDK من gstatic: cache-first، لأن بدونها التطبيق مش هيقدر
     يشتغل offline أصلًا.
   - كل نداءات Firebase (firestore.googleapis.com, identitytoolkit, firebaseio):
     network-only، مفيش كاش ومفيش تدخل.
   - offline.html بيظهر بس لو الصفحة نفسها مش موجودة في الكاش (أول فتحة أونلاين لسه ما حصلتش).
*/

const CACHE_NAME = 'akp-v2-shell-v3';

const SHELL = [
  './',
  './index.html',
  './firebase-config.js',
  './manifest.json',
  './offline.html',
  './icon-192.png',
  './icon-512.png',
  './maskable-512.png',
];

/* Firebase SDK (compat build) — نفس النسخة اللي index.html بيحمّلها. */
const SDK = [
  'https://www.gstatic.com/firebasejs/10.12.2/firebase-app-compat.js',
  'https://www.gstatic.com/firebasejs/10.12.2/firebase-auth-compat.js',
  'https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore-compat.js',
];

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) =>
      Promise.all(
        SHELL.concat(SDK).map((url) =>
          cache.add(new Request(url, { cache: 'reload' })).catch(() => undefined)
        )
      )
    )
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

function cacheFirst(request, fallbackUrl) {
  return caches.match(request, { ignoreSearch: true }).then((hit) => {
    const network = fetch(request)
      .then((response) => {
        if (response && (response.ok || response.type === 'opaque')) {
          const copy = response.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(request, copy)).catch(() => undefined);
        }
        return response;
      })
      .catch(() => undefined);

    if (hit) return hit;

    return network.then((response) => {
      if (response) return response;
      return fallbackUrl
        ? caches.match(fallbackUrl, { ignoreSearch: true }).then((fallback) => fallback || Response.error())
        : Response.error();
    });
  });
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);

  /* نداءات Firebase نفسها: شبكة فقط. */
  const isFirebaseApi =
    /(^|\.)googleapis\.com$/.test(url.hostname) ||
    /(^|\.)firebaseio\.com$/.test(url.hostname) ||
    /(^|\.)firebaseapp\.com$/.test(url.hostname);
  if (isFirebaseApi) return;

  /* Firebase SDK من gstatic: من الكاش. */
  if (url.hostname === 'www.gstatic.com' && url.pathname.indexOf('/firebasejs/') === 0) {
    event.respondWith(cacheFirst(request));
    return;
  }

  /* أي أصل تاني برّه الموقع: سيبه للشبكة. */
  if (url.origin !== self.location.origin) return;

  /* فتح الصفحة: الهيكل من الكاش، والتحديث في الخلفية. */
  if (request.mode === 'navigate') {
    event.respondWith(cacheFirst(request, './offline.html'));
    return;
  }

  event.respondWith(cacheFirst(request));
});
