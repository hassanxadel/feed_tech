import 'package:web/web.dart' as web;

/// Opens the page again: the site serves everything with no-cache and no service worker, so this is the new build.
void reloadPage() => web.window.location.reload();
