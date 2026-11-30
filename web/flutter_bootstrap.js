{{flutter_js}}
{{flutter_build_config}}
// No Flutter service worker: it cached nothing (--pwa-strategy=none) but made start-up wait up to 4 s after
// every update. Remove the one older builds registered; the push worker (firebase-messaging-sw.js) stays.
navigator.serviceWorker?.getRegistrations().then((rs) => rs
  .filter((r) => (r.active || r.waiting || r.installing)?.scriptURL.includes('flutter_service_worker.js'))
  .forEach((r) => r.unregister()));
_flutter.loader.load();
