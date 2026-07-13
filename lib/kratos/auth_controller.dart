import 'package:flutter/foundation.dart';

import 'kratos_client.dart';
import 'kratos_models.dart';
import 'session_store.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// App-wide auth state. Owns the session token lifecycle: bootstrap from secure
/// storage, adopt a token after login/registration, and clear on logout.
class AuthController extends ChangeNotifier {
  AuthController({KratosClient? client, SessionStore? store})
      : client = client ?? KratosClient(),
        _store = store ?? SessionStore();

  final KratosClient client;
  final SessionStore _store;

  AuthStatus status = AuthStatus.unknown;
  KratosSession? session;
  String? _token;

  String? get token => _token;

  /// Called at startup: read any stored token and validate it via whoami.
  Future<void> bootstrap() async {
    final stored = await _store.read();
    if (stored == null || stored.isEmpty) {
      _setUnauthenticated();
      return;
    }
    try {
      final s = await client.whoami(stored);
      if (s != null && s.active) {
        _token = stored;
        session = s;
        status = AuthStatus.authenticated;
        notifyListeners();
        return;
      }
    } on KratosException {
      // Network/other error at boot — treat as logged out; user can retry.
    }
    await _store.clear();
    _setUnauthenticated();
  }

  /// Adopt a freshly issued session token (from login or registration).
  Future<void> onAuthenticated(KratosLoginSuccess success) async {
    _token = success.sessionToken;
    session = KratosSession(success.session);
    await _store.write(success.sessionToken);
    status = AuthStatus.authenticated;
    notifyListeners();
  }

  Future<void> logout() async {
    final t = _token;
    if (t != null) {
      try {
        await client.logout(t);
      } catch (_) {
        // best-effort revoke
      }
    }
    await _store.clear();
    _token = null;
    session = null;
    _setUnauthenticated();
  }

  void _setUnauthenticated() {
    status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }
}
