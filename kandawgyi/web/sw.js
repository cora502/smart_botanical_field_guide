// Kandawgyi Botanical Field Guide - Custom Offline-First PWA Service Worker
const CACHE_NAME = 'kandawgyi-pwa-v5';

// Core App Shell, CanvasKit, local 3D viewer, bundled seed data & .glb models
const PRECACHE_URLS = [
  './',
  './index.html',
  './manifest.json',
  './favicon.png',
  './version.json',
  './flutter.js',
  './flutter_bootstrap.js',
  './main.dart.js',
  './js/model-viewer.min.js',
  './js/jsqr.js',
  './js/zxing-library.min.js',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png',
  './canvaskit/canvaskit.js',
  './canvaskit/canvaskit.wasm',
  './canvaskit/chromium/canvaskit.js',
  './canvaskit/chromium/canvaskit.wasm',
  './canvaskit/webparagraph/canvaskit.js',
  './canvaskit/webparagraph/canvaskit.wasm',
  './canvaskit/skwasm.js',
  './canvaskit/skwasm.wasm',
  './assets/AssetManifest.bin',
  './assets/AssetManifest.bin.json',
  './assets/FontManifest.json',
  './assets/fonts/MaterialIcons-Regular.otf',
  './assets/fonts/fallback/Roboto-Regular.ttf',
  './assets/assets/fonts/NotoSans-Regular.ttf',
  './assets/assets/fonts/NotoSans-Bold.ttf',
  './assets/assets/fonts/NotoSansMyanmar-Regular.ttf',
  './assets/assets/fonts/NotoSansMyanmar-Bold.ttf',
  './assets/packages/cupertino_icons/assets/CupertinoIcons.ttf',
  './assets/shaders/ink_sparkle.frag',
  './assets/shaders/stretch_effect.frag',
  './assets/assets/data/seed_data.json',
  './assets/assets/models/medicinal.glb',
  './assets/assets/models/orchid.glb',
  './assets/assets/models/orchid_03-1796878935.glb',
  './assets/assets/models/rose.glb',
  './assets/assets/models/rose_02-1796961874.glb',
  './assets/assets/models/rose_02-1796962883.glb',
  './assets/assets/models/sample_plant.glb',
  './assets/assets/models/waterlily.glb',
  './assets/assets/models/water_02-1796878897.glb'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then(async (cache) => {
      await Promise.allSettled(
        PRECACHE_URLS.map(async (url) => {
          try {
            const response = await fetch(url, { cache: 'reload' });
            if (response && response.ok) {
              await cache.put(url, response);
            }
          } catch (_) {
            // Ignore optional files that may not exist in all build modes
          }
        })
      );
    }).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(
        keys
          .filter((key) => key.startsWith('kandawgyi-pwa-') && key !== CACHE_NAME)
          .map((key) => caches.delete(key))
      )
    ).then(() => self.clients.claim())
  );
});

function isCacheableStaticAsset(url) {
  if (url.origin !== self.location.origin) return false;
  if (url.pathname.includes('/api/')) return false;
  return true;
}

function mapCdnFallbackPath(url) {
  // Fallback for CanvasKit if Flutter attempts to load from gstatic CDN offline
  if (url.hostname === 'www.gstatic.com' && url.pathname.includes('/flutter-canvaskit/')) {
    const marker = '/flutter-canvaskit/';
    const rest = url.pathname.split(marker)[1] || '';
    const slashIndex = rest.indexOf('/');
    if (slashIndex !== -1) {
      const subPath = rest.slice(slashIndex + 1);
      return './canvaskit/' + subPath;
    }
  }
  // Fallback if model_viewer_plus ever attempts to load model-viewer from a CDN
  if (url.pathname.endsWith('/model-viewer.min.js')) {
    return './js/model-viewer.min.js';
  }
  return null;
}

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);

  // Never intercept backend API requests
  if (url.pathname.includes('/api/')) return;

  // Handle known CDN assets (CanvasKit / model-viewer) with local cache fallback
  const cdnFallback = mapCdnFallbackPath(url);
  if (cdnFallback) {
    event.respondWith(
      caches.match(cdnFallback, { ignoreSearch: true }).then((cachedLocal) => {
        if (cachedLocal) return cachedLocal;
        return caches.match(request, { ignoreSearch: true }).then((cachedReq) => {
          if (cachedReq) return cachedReq;
          return fetch(request).then((networkResp) => {
            if (networkResp && networkResp.ok) {
              const copy = networkResp.clone();
              caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
            }
            return networkResp;
          });
        });
      })
    );
    return;
  }

  if (!isCacheableStaticAsset(url)) return;

  // Cache-First Strategy for App Shell, CanvasKit, seed_data.json, and .glb models
  event.respondWith(
    caches.match(request, { ignoreSearch: true }).then((cached) => {
      if (cached) {
        return cached;
      }

      return fetch(request)
        .then((networkResponse) => {
          if (
            networkResponse &&
            networkResponse.status === 200 &&
            (networkResponse.type === 'basic' || networkResponse.type === 'cors')
          ) {
            const responseToCache = networkResponse.clone();
            caches.open(CACHE_NAME).then((cache) => {
              cache.put(request, responseToCache);
            });
          }
          return networkResponse;
        })
        .catch(() => {
          // Offline navigation fallback to cached App Shell
          if (request.mode === 'navigate') {
            return caches.match('./index.html');
          }
          return Response.error();
        });
    })
  );
});
