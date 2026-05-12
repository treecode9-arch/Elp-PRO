importScripts('https://www.gstatic.com/firebasejs/10.7.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.7.1/firebase-messaging-compat.js');

firebase.initializeApp({
   apiKey: "AIzaSyDoUTLkQ3PxD-7XKvKcVL4chInPhMXZduc",
  authDomain: "express-logistics-pro.firebaseapp.com",
  databaseURL: "https://express-logistics-pro-default-rtdb.firebaseio.com",
  projectId: "express-logistics-pro",
  storageBucket: "express-logistics-pro.firebasestorage.app",
  messagingSenderId: "1053851385035",
  appId: "1:1053851385035:web:8ccbb67e0cf9810e4f6f4e"
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload?.notification?.title || 'Notification';
  const options = {
    body: payload?.notification?.body,
    icon: payload?.notification?.icon || '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    data: payload?.data,
  };

  return self.registration.showNotification(title, options);
});

// ── Handle notification click — focus or open the app ──
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((windowClients) => {
      for (const client of windowClients) {
        if (client.url.includes(self.location.origin) && 'focus' in client) {
          return client.focus();
        }
      }
      return clients.openWindow('/');
    })
  );
});
