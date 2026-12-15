// Admin access to the local Firebase emulators, for the integration tests only: create test data the app
// cannot make by itself (an ad that already expired), check what a flow saved, and delete everything a test
// created. "Bearer owner" is the emulators' built-in admin token: it skips the security rules and works only
// on the emulators, never on a real Firebase project.

import 'dart:convert';
import 'dart:io';

/// The phone reaches the emulators on this computer through `adb reverse` (see test_automation/).
const emulatorHost = '127.0.0.1';
const firestorePort = 8085, authPort = 9099, storagePort = 9199;

class Emu {
  Emu(this.project, this.bucket);
  final String project, bucket;
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  String get _docs => '/v1/projects/$project/databases/(default)/documents';

  Future<Object?> _call(String method, int port, String path, {Object? body, Map<String, Object>? query}) async {
    final uri = Uri(scheme: 'http', host: emulatorHost, port: port, path: path, queryParameters: query);
    final req = await _http.openUrl(method, uri);
    req.headers.set('Authorization', 'Bearer owner');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode == 404 && method == 'GET') return null;
    if (res.statusCode >= 300) throw HttpException('$method $path → ${res.statusCode}: $text');
    return res.headers.contentType?.mimeType == 'application/json' ? jsonDecode(text) : text;
  }

  /// True when the Firestore, Auth and Storage emulators answer.
  Future<bool> reachable() async {
    try {
      await _call('GET', firestorePort, '/');
      await _call('GET', authPort, '/');
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Sign-in accounts ─────────────────────────────────────────────────────────

  String get _accounts => '/identitytoolkit.googleapis.com/v1/projects/$project/accounts';

  /// A new e-mail/password account; returns its uid.
  Future<String> signUp(String email, String password) async {
    final r = await _call('POST', authPort, '/identitytoolkit.googleapis.com/v1/accounts:signUp',
        body: {'email': email, 'password': password}, query: {'key': 'emulator'}) as Map<String, dynamic>;
    return r['localId'] as String;
  }

  /// Replaces the account's custom claims (as the Admin SDK's setCustomUserClaims).
  Future<void> setClaims(String uid, Map<String, Object> claims) =>
      _call('POST', authPort, '$_accounts:update', body: {'localId': uid, 'customAttributes': jsonEncode(claims)});

  /// The uid of the account signed in with [email], or null.
  Future<String?> uidOf(String email) async {
    final r = await _call('POST', authPort, '$_accounts:lookup', body: {'email': [email]}) as Map<String, dynamic>?;
    return ((r?['users'] as List?)?.firstOrNull as Map?)?['localId'] as String?;
  }

  Future<void> setPassword(String uid, String password) =>
      _call('POST', authPort, '$_accounts:update', body: {'localId': uid, 'password': password});

  // ── Firestore ──────────────────────────────────────────────────────────────

  /// One document as plain Dart values, or null when it does not exist.
  Future<Map<String, Object?>?> get(String path) async {
    final d = await _call('GET', firestorePort, '$_docs/$path') as Map<String, dynamic>?;
    return d == null ? null : _decodeFields(d['fields']);
  }

  /// Creates or overwrites a document. Returns its path.
  Future<String> set(String path, Map<String, Object?> data) async {
    await _call('PATCH', firestorePort, '$_docs/$path', body: {'fields': _encodeFields(data)});
    return path;
  }

  /// Changes only the given fields.
  Future<void> patch(String path, Map<String, Object?> data) => _call('PATCH', firestorePort, '$_docs/$path',
      body: {'fields': _encodeFields(data)}, query: {'updateMask.fieldPaths': data.keys.toList()});

  Future<void> delete(String path) => _call('DELETE', firestorePort, '$_docs/$path');

  /// Documents of [collection] whose [field] equals [value]: (path, data).
  Future<List<(String, Map<String, Object?>)>> where(String collection, String field, Object value,
      {String op = 'EQUAL'}) async {
    final r = await _call('POST', firestorePort, '$_docs:runQuery', body: {
      'structuredQuery': {
        'from': [
          {'collectionId': collection}
        ],
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': field},
            'op': op,
            'value': _encode(value),
          }
        },
      }
    }) as List;
    return [
      for (final row in r.cast<Map<String, dynamic>>())
        if (row['document'] != null)
          (_pathOf(row['document']['name'] as String), _decodeFields(row['document']['fields']))
    ];
  }

  /// The documents directly under [path] (a collection or subcollection): their paths.
  Future<List<String>> list(String path) async {
    final r = await _call('GET', firestorePort, '$_docs/$path', query: {'pageSize': '300'}) as Map<String, dynamic>?;
    return [for (final d in (r?['documents'] as List? ?? const [])) _pathOf((d as Map)['name'] as String)];
  }

  String _pathOf(String name) => name.substring(name.indexOf('/documents/') + '/documents/'.length);

  // ── Auth and Storage ───────────────────────────────────────────────────────

  Future<void> deleteAccount(String uid) => _call('POST', authPort,
      '/identitytoolkit.googleapis.com/v1/projects/$project/accounts:delete', body: {'localId': uid});

  /// Names of the files under [prefix] in Cloud Storage.
  Future<List<String>> files(String prefix) async {
    final r = await _call('GET', storagePort, '/v0/b/$bucket/o', query: {'prefix': prefix}) as Map<String, dynamic>?;
    return [for (final i in (r?['items'] as List? ?? const [])) (i as Map)['name'] as String];
  }

  Future<void> deleteFile(String name) =>
      _call('DELETE', storagePort, '/v0/b/$bucket/o/${Uri.encodeComponent(name)}');

  // ── Cleanup ────────────────────────────────────────────────────────────────

  /// Deletes everything that belongs to the test users [uids]: their documents in every collection the app
  /// writes, subcollections included (their papers too), and their sign-in accounts.
  Future<void> deleteUsers(Iterable<String> uids) async {
    for (final uid in uids) {
      final doomed = <String>{};
      Future<void> add(String col, String field, {String op = 'EQUAL'}) async =>
          doomed.addAll([for (final (p, _) in await where(col, field, uid, op: op)) p]);
      await add('ads', 'sellerId');
      await add('priceHistory', 'sellerId');
      await add('requests', 'buyerId');
      await add('priceRequests', 'parties', op: 'ARRAY_CONTAINS');
      await add('notifications', 'to');
      await add('photos', 'owner');
      for (final (p, _) in await where('negotiations', 'parties', uid, op: 'ARRAY_CONTAINS')) {
        doomed.addAll(await list('$p/steps'));
        doomed.add(p);
      }
      for (final (p, _) in await where('orders', 'parties', uid, op: 'ARRAY_CONTAINS')) {
        doomed.addAll(await list('$p/contacts'));
        doomed.add(p);
      }
      doomed.addAll(await list('users/$uid/private'));
      doomed.addAll(await list('users/$uid/searches'));
      doomed.addAll(await list('verification/$uid/files'));
      await add('phoneIndex', 'uid');
      for (final (p, _) in await where('otpRequests', 'uid', uid)) {
        final id = p.split('/').last;
        doomed.addAll([p, 'otpSecrets/$id', 'otpAttempts/$id']);
      }
      doomed.addAll(['users/$uid', 'moderation/$uid', 'verification/$uid', 'phoneVerifications/$uid']);
      for (final p in doomed) {
        await delete(p);
      }
      // Papers sent to Cloud Storage by older builds (FeatureFlags.papersInStorage); no emulator, nothing to do.
      for (final f in await files('verification/$uid/').catchError((Object _) => <String>[])) {
        await deleteFile(f);
      }
      await deleteAccount(uid).catchError((Object _) {}); // already gone (deleted in the app) is fine
    }
  }

  // ── Firestore REST values ──────────────────────────────────────────────────

  static Map<String, Object?> _encodeFields(Map<String, Object?> m) => {for (final e in m.entries) e.key: _encode(e.value)};

  static Map<String, Object?> _encode(Object? v) => switch (v) {
        null => {'nullValue': null},
        bool b => {'booleanValue': b},
        int i => {'integerValue': '$i'},
        double d => {'doubleValue': d},
        String s => {'stringValue': s},
        DateTime t => {'timestampValue': t.toUtc().toIso8601String()},
        List l => {
            'arrayValue': {'values': [for (final x in l) _encode(x)]}
          },
        Map m => {
            'mapValue': {'fields': _encodeFields(m.cast<String, Object?>())}
          },
        _ => throw ArgumentError('Cannot store $v in Firestore'),
      };

  static Map<String, Object?> _decodeFields(Object? fields) =>
      {for (final e in ((fields as Map?) ?? const {}).entries) e.key as String: _decode(e.value as Map)};

  static Object? _decode(Map v) {
    final (type, x) = (v.keys.first as String, v.values.first);
    return switch (type) {
      'integerValue' => int.parse(x as String),
      'doubleValue' => (x as num).toDouble(),
      'timestampValue' => DateTime.parse(x as String),
      'arrayValue' => [for (final e in ((x as Map)['values'] as List? ?? const [])) _decode(e as Map)],
      'mapValue' => _decodeFields((x as Map)['fields']),
      'nullValue' => null,
      _ => x, // string, boolean, reference
    };
  }
}
