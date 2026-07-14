import 'package:flutter/foundation.dart';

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
class ChatController extends ChangeNotifier {
  // `_auth` is private and `auth` is the public named param, so `this._auth`
  // (the initializing-formal the linter wants) isn't legal — suppress it.
  ChatController({required AuthController auth, AgentClient? client})
      // ignore: prefer_initializing_formals
      : _auth = auth,
        _client = client ?? AgentClient();

  final AuthController _auth;
  final AgentClient _client;

  final List<ChatMessage> messages = [];
  bool sending = false;
  String? error;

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

  void clear() {
    messages.clear();
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}
