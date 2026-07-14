import 'package:flutter/foundation.dart';

import '../data/chat_store.dart';
import '../data/prest_client.dart';
import '../kratos/auth_controller.dart';
import '../logging.dart';
import 'agent_client.dart';

class ChatMessage {
  ChatMessage({required this.role, this.content = ''});
  final String role; // 'user' | 'assistant'
  String content;

  bool get isUser => role == 'user';
}

/// Holds the chat transcript and drives streaming turns against the agent.
///
/// Turns are persisted to pREST (`sessions` + `messages`) via [ChatRepo] so a
/// conversation survives app restarts and appears in the recents list.
/// Persistence is **best-effort** — a pREST failure never blocks or breaks a
/// live chat turn (the UI still streams); it just isn't saved.
class ChatController extends ChangeNotifier {
  // `_auth` is private and `auth` is the public named param, so `this._auth`
  // (the initializing-formal the linter wants) isn't legal — suppress it.
  ChatController({required AuthController auth, AgentClient? client, ChatRepo? repo})
      // ignore: prefer_initializing_formals
      : _auth = auth,
        _client = client ?? AgentClient(),
        _repo = repo ?? ChatRepo(prest: PrestClient(token: (() => auth.token)));

  static const _model = 'kawai-auto';

  final AuthController _auth;
  final AgentClient _client;
  final ChatRepo _repo;

  final List<ChatMessage> messages = [];
  bool sending = false;
  bool loading = false;
  String? error;

  /// The pREST `sessions.id` this transcript is persisted under. Null until the
  /// first turn creates one (or a saved conversation is opened).
  String? sessionId;

  /// Sends [text] and streams the assistant reply into the last message.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || sending) return;

    final token = _auth.token;
    if (token == null) {
      log.w('Chat: send attempted without a session token');
      error = 'You are not signed in.';
      notifyListeners();
      return;
    }

    error = null;
    messages.add(ChatMessage(role: 'user', content: trimmed));
    log.i('Chat: sending message (${trimmed.length} chars)');

    // Snapshot the history to send BEFORE adding the empty assistant slot.
    final payload =
        messages.map((m) => {'role': m.role, 'content': m.content}).toList();

    final assistant = ChatMessage(role: 'assistant');
    messages.add(assistant);
    sending = true;
    notifyListeners();

    // Ensure a persisted session exists and save the user turn first, so the
    // assistant reply is stored after it (created_at ordering). Best-effort.
    await _ensureSessionAndSaveUser(trimmed);

    try {
      await for (final chunk
          in _client.streamChat(sessionToken: token, messages: payload)) {
        assistant.content += chunk;
        notifyListeners();
      }
      if (assistant.content.isEmpty) {
        log.w('Chat: assistant returned an empty response');
        assistant.content = '(no response)';
      } else {
        log.i('Chat: turn complete (${assistant.content.length} chars)');
        await _persistAssistant(assistant.content);
      }
    } on AgentException catch (e, st) {
      error = e.message;
      log.e('Chat: agent error (${e.status})', e, st);
      if (assistant.content.isEmpty) messages.remove(assistant);
      // Session died — bounce to login so the user can re-auth.
      if (e.status == 401) await _auth.logout();
    } catch (e, st) {
      error = 'Something went wrong. Please try again.';
      log.e('Chat: unexpected error', e, st);
      if (assistant.content.isEmpty) messages.remove(assistant);
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  /// Loads a saved conversation into the transcript.
  Future<void> openSession(Session s) async {
    if (sending) return;
    sessionId = s.id;
    loading = true;
    messages.clear();
    error = null;
    notifyListeners();
    try {
      final rows = await _repo.listMessages(s.id);
      messages.addAll(
        rows.map((r) => ChatMessage(role: r.role, content: r.content)),
      );
      log.i('Chat: opened session ${s.id} (${rows.length} messages)');
    } catch (e, st) {
      error = 'Could not load this conversation.';
      log.e('Chat: load session failed', e, st);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Fetches the recents list (newest-first). Surfaced for the conversations UI.
  Future<List<Session>> loadSessions() => _repo.listSessions();

  /// Deletes a saved conversation; resets the transcript if it was open.
  Future<void> removeSession(String id) async {
    await _repo.deleteSession(id);
    if (id == sessionId) newChat();
  }

  /// Resets to an empty, unsaved conversation.
  void newChat() {
    if (sending) return;
    messages.clear();
    sessionId = null;
    error = null;
    notifyListeners();
  }

  Future<void> _ensureSessionAndSaveUser(String text) async {
    try {
      if (sessionId == null) {
        final s = await _repo.createSession(_titleFrom(text));
        sessionId = s.id;
      }
      await _repo.saveMessage(
        sessionId: sessionId!,
        role: 'user',
        content: text,
      );
    } catch (e, st) {
      log.w('Chat: persist user turn failed (non-fatal)', e, st);
    }
  }

  Future<void> _persistAssistant(String content) async {
    final sid = sessionId;
    if (sid == null) return;
    try {
      await _repo.saveMessage(
        sessionId: sid,
        role: 'assistant',
        content: content,
        model: _model,
      );
      await _repo.touchSession(sid);
    } catch (e, st) {
      log.w('Chat: persist assistant turn failed (non-fatal)', e, st);
    }
  }

  /// Derives a conversation title from the first user message (single line,
  /// trimmed to a reasonable length).
  String _titleFrom(String text) {
    final oneLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length <= 60 ? oneLine : '${oneLine.substring(0, 57)}…';
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}
