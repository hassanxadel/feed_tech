{{flutter_js}}
{{flutter_build_config}}
// No Flutter service worker: it cached nothing (--pwa-strategy=none) but made start-up wait up to 4 s after
// every update. Remove the one older builds registered; the push worker (firebase-messaging-sw.js) stays, and looks
// for its new version at each start.
navigator.serviceWorker?.getRegistrations().then((rs) => rs.forEach((r) =>
  (r.active || r.waiting || r.installing)?.scriptURL.includes('flutter_service_worker.js')
    ? r.unregister() : r.update().catch(() => {})));
_flutter.loader.load();
