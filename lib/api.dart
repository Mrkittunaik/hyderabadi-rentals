import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// This build. Keep both in step with `version:` in pubspec.yaml.
const appVersion = '1.7.2', appBuild = int.fromEnvironment('BUILD', defaultValue: 11);

/// The server. Another can be used with --dart-define=API=http://10.0.2.2:4020
const apiBase = String.fromEnvironment('API', defaultValue: 'https://rentals.dmflowapp.in');

/// Something the person can read. [status] is 0 when the server could not be reached.
class ApiError implements Exception {
  const ApiError(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

class Api {
  Api({this.base = apiBase, http.Client? client}) : _http = client ?? http.Client();
  final String base;
  final http.Client _http;
  String? token;

  /// A scrambled code for this phone, so posts are counted for the phone and not only the account.
  String device = '';

  Future<Map<String, dynamic>> call(String method, String path, [Map<String, dynamic>? body]) => _send(method, path, body == null ? null : utf8.encode(jsonEncode(body)), 'application/json', 20);

  /// Uploads one photo and gives its name on the server.
  Future<String> photo(Uint8List bytes) async => (await _send('POST', 'photos', bytes, 'application/octet-stream', 90))['id'] as String;

  Future<Map<String, dynamic>> _send(String method, String path, List<int>? body, String type, int seconds) async {
    final http.Response r;
    try {
      final q = http.Request(method, Uri.parse('$base/api/$path'));
      q.headers['X-App-Build'] = '$appBuild';
      if (device.isNotEmpty) q.headers['X-Device'] = device;
      if (token != null) q.headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        q.headers['Content-Type'] = type;
        q.bodyBytes = body;
      }
      r = await http.Response.fromStream(await _http.send(q)).timeout(Duration(seconds: seconds));
    } catch (_) {
      throw const ApiError('Could not reach the server. Check your internet and try again.');
    }
    Map<String, dynamic>? j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode == 200 && j != null) return j;
    throw ApiError(j?['error'] as String? ?? 'The server is busy. Try again in a minute.', r.statusCode);
  }
}
