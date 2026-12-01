// 自毁清理型 ServiceWorker：挽救此前被旧版 SW 缓存锁死的 iOS Safari 桌面 PWA
self.addEventListener('install', function() {
  self.skipWaiting();
});

self.addEventListener('activate', function(event) {
  event.waitUntil(
    caches.keys().then(function(keys) {
      return Promise.all(keys.map(function(k) { return caches.delete(k); }));
    }).then(function() {
      return self.registration.unregister();
    }).then(function() {
      return self.clients.matchAll();
    }).then(function(clients) {
      clients.forEach(function(c) {
        if (c.url && 'navigate' in c) {
          c.navigate(c.url);
        }
      });
    })
  );
});
