import 'package:flutter/foundation.dart';

import '../logging.dart';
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
      log.i('Bootstrap: no stored session, unauthenticated');
      _setUnauthenticated();
      return;
    }
    try {
      final s = await client.whoami(stored);
      if (s != null && s.active) {
        _token = stored;
        session = s;
        status = AuthStatus.authenticated;
        setLoggingUserContext(sessionId: s.identityId);
        log.i('Bootstrap: session resumed');
        notifyListeners();
        return;
      }
      log.i('Bootstrap: stored session inactive, clearing');
    } on KratosException catch (e, st) {
      // Network/other error at boot — treat as logged out; user can retry.
      log.w('Bootstrap: whoami failed, treating as logged out', e, st);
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
    setLoggingUserContext(sessionId: session?.identityId);
    log.i('Authenticated: session adopted');
    notifyListeners();
  }

  Future<void> logout() async {
    final t = _token;
    log.i('Logout (revoke=${t != null})');
    if (t != null) {
      try {
        await client.logout(t);
      } catch (e, st) {
        // best-effort revoke
        log.w('Logout: server revoke failed', e, st);
      }
    }
    await _store.clear();
    _token = null;
    session = null;
    resetLoggingContext();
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
