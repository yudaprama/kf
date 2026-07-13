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
}
