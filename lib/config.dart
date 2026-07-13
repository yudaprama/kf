/// Runtime configuration.
///
/// The Kratos public API is fronted by the shared Ory Oathkeeper edge at
/// `https://backend.getkawai.com/.ory/kratos/public` (see kratos.yaml
/// `KRATOS_PUBLIC_BASE_URL`). Mobile clients hit Kratos **native API flows**
/// (`/self-service/*/api`), which return JSON + a session token instead of
/// doing browser redirects.
///
/// Override at build/run time with:
///   flutter run --dart-define=KRATOS_URL=http://10.0.2.2:4455/.ory/kratos/public
/// (10.0.2.2 is the Android emulator's alias for the host machine's localhost.)
class AppConfig {
  static const String kratosUrl = String.fromEnvironment(
    'KRATOS_URL',
    defaultValue: 'https://backend.getkawai.com/.ory/kratos/public',
  );

  /// Custom URL scheme for the native OIDC (social sign-in) deep-link callback.
  /// Must match the `<data android:scheme>` in AndroidManifest.xml and be listed
  /// (as [oidcCallbackUrl]) in Kratos `selfservice.allowed_return_urls`.
  static const String oidcCallbackScheme = 'kawai';

  /// Full return_to URL Kratos redirects to after the browser OAuth handshake.
  /// Kratos appends `?code=<return_to_code>` which we exchange for a session
  /// token via `/sessions/token-exchange`.
  static const String oidcCallbackUrl = 'kawai://oidc-callback';
}
