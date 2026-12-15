// Shows browser push notifications while the app is closed (Firebase Cloud Messaging).
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');
// Firebase Hosting answers this with the settings of the project the site belongs to (test or production).
importScripts('/__/firebase/init.js');

// The dashboard installed on a staff phone (docs/MANUAL_OTP.md): each sign-up code request arrives as data only,
// from the Apps Script, and is shown so it pops up with sound and stays until tapped, even on a locked phone.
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
    badge: '/icons/Icon-192.png',
    lang: 'ar',
    dir: 'rtl',
    data: { kind: 'otp', id: d.id },
  });
});

// Tapping a notification opens (or focuses) the app; a code request opens its page in the dashboard.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const d = event.notification.data || {};
  const otp = d.kind === 'otp' && d.id;
  event.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
    for (const c of list) {
      if (!('focus' in c)) continue;
      if (otp) c.postMessage({ kind: 'otp', id: d.id });
      return c.focus();
    }
    return clients.openWindow(otp ? '/otp-requests/' + encodeURIComponent(d.id) : '/');
  }));
});
