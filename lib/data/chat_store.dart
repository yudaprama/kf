import 'ids.dart';
import 'prest_client.dart';

/// A chat conversation row (pREST `sessions` table). Only the columns the mobile
/// UI needs; `user_id`/`workspace_id` are edge-injected and never read here.
class Session {
  Session({required this.id, this.title, this.updatedAt, this.createdAt});

  final String id;
  final String? title;
  final DateTime? updatedAt;
  final DateTime? createdAt;

  factory Session.fromJson(Map<String, dynamic> j) => Session(
        id: j['id'] as String,
        title: j['title'] as String?,
        updatedAt: _parseTs(j['updated_at']),
        createdAt: _parseTs(j['created_at']),
      );

  String get displayTitle =>
      (title == null || title!.trim().isEmpty) ? 'New chat' : title!.trim();
}

/// A persisted message row (pREST `messages` table).
class MessageRow {
  MessageRow({required this.id, required this.role, required this.content});

  final String id;
  final String role; // 'user' | 'assistant'
  final String content;

  factory MessageRow.fromJson(Map<String, dynamic> j) => MessageRow(
        id: j['id'] as String,
        role: (j['role'] as String?) ?? 'assistant',
        content: (j['content'] as String?) ?? '',
      );
}

DateTime? _parseTs(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// Server-backed chat persistence over pREST — the mobile equivalent of
/// `web/src/lib/sessions.ts` + `messages.ts`. The Plano proxy is stateless, so
/// each turn is stored here for reload across app launches.
class ChatRepo {
  // ignore: prefer_initializing_formals
  ChatRepo({required PrestClient prest}) : _prest = prest;

  final PrestClient _prest;

  /// Newest-first active conversations (server-side ordered + paged).
  Future<List<Session>> listSessions() async {
    final rows = await _prest.list(
      'sessions',
      '_order=-updated_at&_page_size=100&archived=false',
    );
    return rows.map(Session.fromJson).toList();
  }

  /// Creates a conversation with [title]; the id is minted client-side.
  Future<Session> createSession(String title) async {
    final row = await _prest.insert('sessions', {
      'id': newId('sessions'),
      'title': title,
    });
    return Session.fromJson(row);
  }

  Future<void> renameSession(String id, String title) =>
      _prest.update('sessions', 'id=$id', {'title': title});

  Future<void> deleteSession(String id) => _prest.remove('sessions', 'id=$id');

  /// Bumps `updated_at` so the conversation floats to the top of the recents
  /// list after a new turn. Best-effort — callers should not block chat on it.
  Future<void> touchSession(String id) => _prest.update(
        'sessions',
        'id=$id',
        {'updated_at': DateTime.now().toUtc().toIso8601String()},
      );

  /// A session's messages in chronological order.
  Future<List<MessageRow>> listMessages(String sessionId) async {
    final rows = await _prest.list(
      'messages',
      'session_id=\$eq.$sessionId&_order=created_at&_page_size=500',
    );
    return rows.map(MessageRow.fromJson).toList();
  }

  /// Persists one turn. `created_at` is a server default, so ordering follows
  /// insertion order (user turn saved before its assistant reply).
  Future<void> saveMessage({
    required String sessionId,
    required String role,
    required String content,
    String? model,
  }) async {
    await _prest.insert('messages', {
      'id': newId('messages'),
      'role': role,
      'content': content,
      'session_id': sessionId,
      'model': ?model,
    });
  }
}
