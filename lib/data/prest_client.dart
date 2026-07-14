import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../logging.dart';

/// Raised when a pREST request returns a non-2xx status.
class PrestException implements Exception {
  PrestException(this.status, this.body);
  final int status;
  final String body;
  @override
  String toString() => 'PrestException($status): $body';
}

/// Thin client for pREST (flat CRUD) behind the Ory Oathkeeper edge — the Dart
/// counterpart of `web/src/lib/prest.ts`.
///
/// The edge scopes every row to the authenticated user, so the client NEVER
/// sends a `user_id` in filters or bodies. Web authenticates with a Kratos
/// session cookie; mobile has no cookie, so it sends the Kratos session token in
/// `X-Session-Token` (the `prest-*` edge rules validate it via Kratos whoami and
/// inject `X-User-Id`). Omitting `X-Workspace-Id` selects personal scope.
class PrestClient {
  PrestClient({
    required String? Function() token,
    http.Client? httpClient,
    String? baseUrl,
  })  :
        // ignore: prefer_initializing_formals
        _token = token,
        _http = httpClient ?? http.Client(),
        _base = baseUrl ?? AppConfig.backendUrl;

  // pREST connection name (first path segment), NOT a Postgres db name — must be
  // `kawai` to select the registered connection and trigger the user_id scoping.
  static const _db = 'kawai';
  static const _schema = 'public';

  final String? Function() _token;
  final http.Client _http;
  final String _base;

  /// GET /{db}/{schema}/{table}?{query} → a list of rows.
  Future<List<Map<String, dynamic>>> list(String table, [String query = '']) async {
    final qs = query.isEmpty ? '' : '?$query';
    final res = await _send('GET', '/$_db/$_schema/$table$qs');
    final decoded = jsonDecode(res);
    if (decoded is! List) return const [];
    return decoded.cast<Map<String, dynamic>>();
  }

  /// POST /{db}/{schema}/{table} — insert one row; returns the created row.
  Future<Map<String, dynamic>> insert(String table, Map<String, dynamic> row) async {
    final res = await _send('POST', '/$_db/$_schema/$table', body: _encodeBody(row));
    final decoded = jsonDecode(res);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  /// PATCH /{db}/{schema}/{table}?{query} — partial update.
  Future<void> update(String table, String query, Map<String, dynamic> patch) async {
    await _send('PATCH', '/$_db/$_schema/$table?$query', body: _encodeBody(patch));
  }

  /// DELETE /{db}/{schema}/{table}?{query}.
  Future<void> remove(String table, String query) async {
    await _send('DELETE', '/$_db/$_schema/$table?$query');
  }

  Future<String> _send(String method, String path, {String? body}) async {
    final token = _token();
    final req = http.Request(method, Uri.parse('$_base$path'))
      ..headers['Content-Type'] = 'application/json';
    if (token != null) req.headers['X-Session-Token'] = token;
    if (body != null) req.body = body;

    final streamed = await _http.send(req);
    final resText = await streamed.stream.bytesToString();
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      log.w('pREST $method $path failed (${streamed.statusCode})', null, null, {
        'status': '${streamed.statusCode}',
      });
      throw PrestException(streamed.statusCode, resText);
    }
    return resText;
  }

  /// pREST cannot bind a JS/Dart object or list straight to a jsonb column — its
  /// contract requires jsonb values to arrive as JSON *strings* (see prest.ts).
  /// The kawai schema has no native PG-array columns, so JSON-stringifying every
  /// non-primitive value is both safe and correct.
  String _encodeBody(Map<String, dynamic> body) {
    final out = <String, dynamic>{};
    body.forEach((k, v) {
      out[k] = (v != null && (v is Map || v is List)) ? jsonEncode(v) : v;
    });
    return jsonEncode(out);
  }

  void close() => _http.close();
}
