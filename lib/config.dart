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

  /// Plano agent orchestrator (:8001, OpenAI-compatible). Chat completions are
  /// sent here; auth is the Kratos session token in `X-Session-Token` (the edge
  /// `plano-v1` rule validates it via Kratos whoami and injects the billing
  /// actor). No API key needed.
  static const String agentUrl = String.fromEnvironment(
    'AGENT_URL',
    defaultValue: 'https://agent.getkawai.com',
  );

  /// Ory Oathkeeper edge (:4455) fronting pREST — chat persistence (sessions +
  /// messages CRUD) goes here. This is the SAME edge as [kratosUrl], just a
  /// different path prefix (`/kawai/public/<table>`). Auth is the Kratos session
  /// token in `X-Session-Token` (the `prest-*` edge rules validate it via Kratos
  /// whoami and inject `X-User-Id`). No cookie, no API key.
  static const String backendUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'https://backend.getkawai.com',
  );

  /// Custom URL scheme for the native OIDC (social sign-in) deep-link callback.
  /// Must match the `<data android:scheme>` in AndroidManifest.xml and be listed
  /// (as [oidcCallbackUrl]) in Kratos `selfservice.allowed_return_urls`.
  static const String oidcCallbackScheme = 'kawai';

  /// Full return_to URL Kratos redirects to after the browser OAuth handshake.
  /// Kratos appends `?code=<return_to_code>` which we exchange for a session
  /// token via `/sessions/token-exchange`.
  static const String oidcCallbackUrl = 'kawai://oidc-callback';

  /// Grafana Cloud Loki push endpoint. Baked as the default (matching
  /// [kratosUrl]/[agentUrl]); override for a different environment with
  /// `--dart-define=LOKI_URL=https://...`. Remote shipping only activates when
  /// [lokiBasicAuth] is also set (see [logging]), so local dev stays
  /// console-only even though this default is populated.
  static const String lokiUrl = String.fromEnvironment(
    'LOKI_URL',
    defaultValue: 'https://logs-prod-032.grafana.net/loki/api/v1/push',
  );

  /// Grafana Cloud basic-auth for Loki, as `instanceId:apiToken` (e.g.
  /// `1639863:glc_…`). Set via `--dart-define=LOKI_BASIC_AUTH=...` at build
  /// time — never commit this. Required for remote shipping to activate.
  static const String lokiBasicAuth = String.fromEnvironment('LOKI_BASIC_AUTH');
}
