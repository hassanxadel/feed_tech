// The web app left open (the home-screen app above all) does not see a new deploy by itself. Every 15 minutes, and
// whenever it comes back to the screen, it asks the site which build it serves (/build-id.txt, which the deploy
// writes next to the build); when that one is newer, a strip says "نسخة جديدة متاحة" and reloads on a tap.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:material_symbols_icons/symbols.dart';

import 'package:feedtech/core/theme/app_theme.dart';
import 'reload_io.dart' if (dart.library.js_interop) 'reload_web.dart' as platform;

/// The build this app is: `--dart-define=BUILD_ID=<UTC yyyyMMddTHHmm>-<commit>`, as in /build-id.txt. Builds without
/// it (the phone apps) never ask.
String buildId = const String.fromEnvironment('BUILD_ID');

final _id = RegExp(r'^\d{8}T\d{4}-[0-9a-f]{7,40}$');

/// The build the site serves now, or null when that is unknown. Tests replace it.
Future<String?> Function() servedBuild = () async {
  try {
    final r = await http
        .get(Uri.base.resolve('/build-id.txt?t=${DateTime.now().millisecondsSinceEpoch}'))
        .timeout(const Duration(seconds: 15));
    final id = r.body.trim();
    // A deploy without the file answers with index.html (the site's catch-all): that is no build.
    return r.statusCode == 200 && _id.hasMatch(id) ? id : null;
  } catch (_) {
    return null;
  }
};

/// Opens the site again, on its new build. Tests replace it.
void Function() reloadPage = platform.reloadPage;

class NewVersionBar extends StatefulWidget {
  const NewVersionBar({super.key, required this.child});
  final Widget child;
  @override
  State<NewVersionBar> createState() => _NewVersionBarState();
}

class _NewVersionBarState extends State<NewVersionBar> {
  Timer? _timer;
  AppLifecycleListener? _life;
  var _newer = false;

  @override
  void initState() {
    super.initState();
    if (!_id.hasMatch(buildId)) return;
    _check();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => _check());
    _life = AppLifecycleListener(onResume: _check);
  }

  // Only a newer build: a leftover older file (or an older deploy rolled back to) is no reason to reload.
  Future<void> _check() async {
    if (_newer) return;
    final served = await servedBuild();
    if (mounted && served != null && served.compareTo(buildId) > 0) setState(() => _newer = true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        if (_newer)
          Material(
            color: C.green,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
                child: Row(children: [
                  const Icon(Symbols.system_update_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('نسخة جديدة متاحة من فيد تك',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white)),
                  ),
                  TextButton(
                    key: const Key('new-version-reload'),
                    onPressed: reloadPage,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: const Text('تحديث', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            ),
          ),
        Expanded(
            child: _newer ? MediaQuery.removePadding(context: context, removeTop: true, child: widget.child) : widget.child),
      ]);
}
