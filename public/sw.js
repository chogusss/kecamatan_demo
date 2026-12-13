const CACHE_PREFIX = 'pamulang-public-';
const CACHE_NAME = CACHE_PREFIX + 'v1';
const STATIC_FILES = ['/offline.html','/manifest.webmanifest','/icons/icon-192.png','/icons/icon-512.png','/icons/icon-maskable-512.png','/icons/apple-touch-icon.png'];
const PUBLIC_ROUTES = new Set(['/','/profil','/profil/sejarah','/profil/organisasi','/layanan','/statistik','/peta','/berita','/agenda','/galeri','/transparansi','/umkm','/kontak','/faq','/privasi','/pam-ai']);

self.addEventListener('install', event => {
 event.waitUntil(caches.open(CACHE_NAME).then(cache => cache.addAll(STATIC_FILES)));
});

self.addEventListener('activate', event => {
 event.waitUntil((async () => {
  const keys = await caches.keys();
  await Promise.all(keys.filter(key => key.startsWith(CACHE_PREFIX) && key !== CACHE_NAME).map(key => caches.delete(key)));
  await self.clients.claim();
 })());
});

self.addEventListener('message', event => {
 if (event.data && event.data.type === 'SKIP_WAITING') self.skipWaiting();
});

self.addEventListener('fetch', event => {
 const request = event.request;
 const url = new URL(request.url);
 if (request.method !== 'GET' || url.origin !== self.location.origin || request.headers.has('authorization') || request.headers.has('range')) return;
 if (request.mode === 'navigate') {
  if (!PUBLIC_ROUTES.has(url.pathname) || url.search) return;
  event.respondWith(fetch(request,{cache:'no-store'}).catch(async () => (await caches.match('/offline.html',{cacheName:CACHE_NAME})) || new Response('Koneksi internet diperlukan.',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}})));
  return;
 }
 if (!STATIC_FILES.includes(url.pathname) || url.search) return;
 event.respondWith((async () => {
  const cache = await caches.open(CACHE_NAME);
  const cached = await cache.match(request);
  if (cached) return cached;
  return fetch(request);
 })());
});
