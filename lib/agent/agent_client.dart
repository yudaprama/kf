import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../logging.dart';

class AgentException implements Exception {
  AgentException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => 'AgentException($status): $message';
}

/// Streams chat completions from the Plano agent orchestrator
/// (`/v1/chat/completions`, OpenAI-compatible SSE).
///
/// Auth is the Kratos **session token** sent as `X-Session-Token`. The edge
/// (`plano-v1` rule) validates it against Kratos whoami and injects the billing
/// actor — so the mobile client needs no API key.
class AgentClient {
  AgentClient({http.Client? httpClient, String? baseUrl})
      : _http = httpClient ?? http.Client(),
        _base = baseUrl ?? AppConfig.agentUrl;

  final http.Client _http;
  final String _base;

  /// Yields assistant text deltas as they stream in. [messages] is the OpenAI
  /// chat history (`[{role, content}, ...]`).
  Stream<String> streamChat({
    required String sessionToken,
    required List<Map<String, dynamic>> messages,
    String model = 'kawai-auto',
  }) async* {
    final req = http.Request('POST', Uri.parse('$_base/v1/chat/completions'))
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
        'X-Session-Token': sessionToken,
      })
      ..body = jsonEncode({'model': model, 'stream': true, 'messages': messages});

    final resp = await _http.send(req);
    if (resp.statusCode != 200) {
      final body = await resp.stream.bytesToString();
      log.w('Agent: stream request failed (${resp.statusCode})', null, null, {
        'status': '${resp.statusCode}',
      });
      throw AgentException(
        _friendly(resp.statusCode, body),
        status: resp.statusCode,
      );
    }
    log.d('Agent: stream connected, reading deltas');

    final lines =
        resp.stream.transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final data = line.substring(5).trim();
      if (data.isEmpty) continue;
      if (data == '[DONE]') break;
      final delta = _extractContent(data);
      if (delta != null && delta.isNotEmpty) yield delta;
    }
  }

  /// Pulls `choices[0].delta.content` out of one SSE data payload, tolerating
  /// keepalives / partial frames.
  String? _extractContent(String data) {
    try {
      final json = jsonDecode(data) as Map<String, dynamic>;
      final choices = json['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) return null;
      final delta = (choices.first as Map<String, dynamic>)['delta']
          as Map<String, dynamic>?;
      final content = delta?['content'];
      return content is String ? content : null;
    } catch (_) {
      return null;
    }
  }

  String _friendly(int status, String body) {
    switch (status) {
      case 401:
        return 'Session expired. Please sign in again.';
      case 402:
        return 'Out of credits.';
      case 429:
        return 'Too many requests — slow down a moment.';
      default:
        final trimmed = body.trim();
        return trimmed.isEmpty
            ? 'Chat failed ($status).'
            : 'Chat failed ($status): $trimmed';
    }
  }

  void close() => _http.close();
}
