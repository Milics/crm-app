// 自毁清理型 ServiceWorker：挽救此前被旧版 SW 缓存锁死的 iOS Safari 桌面 PWA
// 同时保留老截图永久缓存桶 crm-chat-images-v1 不被清理
self.addEventListener('install', function() {
  self.skipWaiting();
});

self.addEventListener('activate', function(event) {
  event.waitUntil(
    caches.keys().then(function(keys) {
      return Promise.all(
        keys
          .filter(function(k) { return k !== 'crm-chat-images-v1'; })
          .map(function(k) { return caches.delete(k); })
      );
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
