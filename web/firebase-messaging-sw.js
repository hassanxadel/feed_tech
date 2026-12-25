// Shows browser push notifications while the site is closed or behind other tabs (Firebase Cloud Messaging), and opens
// what a tapped one is about. Shared by the app and the dashboard (docs/NOTIFICATIONS.md, docs/MANUAL_OTP.md).

// A new version of this file takes over at once, on devices that installed the site long ago too.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

// Before Firebase's scripts, so this runs before their own handler, which would only bring the site forward.
self.addEventListener('notificationclick', (event) => {
  event.stopImmediatePropagation();
  event.notification.close();
  const shown = event.notification.data || {};
  const d = (shown.FCM_MSG && shown.FCM_MSG.data) || shown;
  const url = !d.kind ? '/'
    : d.kind === 'otp' ? '/otp-requests/' + encodeURIComponent(d.id)
    : '/?' + ['kind', 'target', 'id'].map((k) => k + '=' + encodeURIComponent(d[k] || '')).join('&');
  event.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
    for (const c of list) {
      if (!('focus' in c)) continue;
      if (d.kind) c.postMessage({ kind: d.kind, target: d.target || '', id: d.id || '' });
      return c.focus();
    }
    return clients.openWindow(url);
  }));
});

importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');
// Firebase Hosting answers this with the settings of the project the site belongs to.
importScripts('/__/firebase/init.js');

// The app's notifications carry a title and a text, and Firebase shows them by itself. The dashboard's sign-up code
// requests (docs/MANUAL_OTP.md) arrive as data only, from the Apps Script, and are shown here so they pop up with
// sound and stay until tapped, even on a locked phone.
firebase.messaging().onBackgroundMessage((m) => {
  const d = m.data || {};
  if (d.kind !== 'otp' || !d.id) return;
  return self.registration.showNotification('طلب تفعيل جديد', {
    body: d.body || d.phone || '',
    tag: 'otp-' + d.id, // the same request never shows twice
    renotify: true,
    requireInteraction: true,
    vibrate: [300, 120, 300, 120, 300],
    icon: '/icons/Icon-192.png',
    badge: '/icons/badge-96.png',
    lang: 'ar',
    dir: 'rtl',
    data: { kind: 'otp', id: d.id },
  });
});
