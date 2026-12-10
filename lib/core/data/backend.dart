// Calls to the account backend (backend/ in this repository): JSON in, JSON out. A refusal comes back as
// {error: code, ...figures} and is thrown as an AuthFailure with that code.

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:feedtech/core/env/app_env.dart';
import 'package:feedtech/features/profile/domain/business.dart';

class Backend {
  Backend([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  /// [idToken]: the signed-in user's Firebase ID token, for the routes that need one.
  Future<Map<String, Object?>> post(String path, Map<String, Object?> body, {String? idToken}) async {
    final http.Response r;
    try {
      r = await _client
          .post(Uri.parse('${AppEnv.backendUrl}$path'),
              headers: {'Content-Type': 'application/json', if (idToken != null) 'Authorization': 'Bearer $idToken'},
              body: jsonEncode(body))
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const AuthFailure('network-request-failed');
    }
    Map<String, Object?> json;
    try {
      json = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, Object?>();
    } catch (_) {
      json = const {};
    }
    if (r.statusCode != 200) throw AuthFailure((json['error'] as String?) ?? 'server', json);
    return json;
  }
}
