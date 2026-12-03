// Browser helpers: the dashboard is a web app only.

import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Saves [csv] (from toCsv) as a file Excel opens with Arabic intact.
void saveCsv(String name, String csv) {
  final blob = web.Blob(<JSAny>[utf8.encode(csv).toJS].toJS, web.BlobPropertyBag(type: 'text/csv;charset=utf-8'));
  final url = web.URL.createObjectURL(blob);
  (web.document.createElement('a') as web.HTMLAnchorElement)
    ..href = url
    ..download = name
    ..click();
  Future.delayed(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
}

/// A file name with today's date: feedtech-subscribers-2026-12-02.csv
String csvName(String what) {
  final d = DateTime.now();
  return 'feedtech-$what-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.csv';
}

/// Opens [url] in a new tab, without giving that page a handle on the dashboard.
void openTab(String url) => web.window.open(url, '_blank', 'noopener,noreferrer');
