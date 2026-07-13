import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the Kratos session token in the platform keystore/keychain.
///
/// Unlike the web SPA (which relies on the Kratos session **cookie**), a native
/// mobile client gets a bearer **session token** back from the native login /
/// registration flow. We must store it securely and send it as
/// `X-Session-Token` on every authenticated request.
class SessionStore {
  // flutter_secure_storage 10.x uses RSA-OAEP + AES-GCM by default on Android
  // (the deprecated encryptedSharedPreferences option was removed), so the
  // default constructor already gives strong at-rest encryption.
  SessionStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'kratos_session_token';

  Future<String?> read() => _storage.read(key: _key);

  Future<void> write(String token) => _storage.write(key: _key, value: token);

  Future<void> clear() => _storage.delete(key: _key);
}
