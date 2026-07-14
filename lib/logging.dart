import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show kDebugMode, kIsWeb, kReleaseMode;
import 'package:loki_logger/loki_logger.dart';

import 'config.dart';

/// App-wide structured logger.
///
/// Always prints pretty, filtered logs to the console. When `LOKI_URL` is
/// provided at build/run time it also ships batches to a Grafana Loki server
/// (see `AppConfig.lokiUrl`). Call [initLogging] once at startup (before any
/// logging) and [disposeLogging] on shutdown.
LokiLogger? _logger;

/// The singleton [LokiLogger]. Lazily builds with safe defaults if
/// [initLogging] was not called, so it never throws at a call site.
LokiLogger get log => _logger ??= _build();

/// Whether [initLogging] has installed the configured logger.
bool get loggingReady => _logger != null;

/// Installs the global logger with the right level + Loki config. Call once at
/// startup. Safe to call again (no-op after the first).
///
/// - Debug builds default to [Level.trace]; release builds to [Level.info].
/// - Remote Loki shipping is only enabled when `AppConfig.lokiUrl` is non-empty.
void initLogging() {
  if (_logger != null) return;
  LokiLogger.level = kDebugMode ? Level.trace : Level.info;
  _logger = _build();
}

/// Releases the Loki batch timer / HTTP client. Call from the app's dispose path.
void disposeLogging() {
  _logger?.dispose();
  _logger = null;
}

/// Attach the authenticated user (and any other runtime context) as labels on
/// every subsequent log line. Pass `null`/call [resetLoggingContext] on logout.
void setLoggingUserContext({String? userId, String? sessionId}) {
  final l = _logger;
  if (l == null) return;
  final labels = <String, String>{
    'user_id': ?userId,
    'session_id': ?sessionId,
  };
  if (labels.isNotEmpty) l.addLabels(labels);
}

/// Strip all dynamic labels (user, session, …) added via [setLoggingUserContext].
void resetLoggingContext() => _logger?.resetLabels();

LokiLogger _build() {
  final host = AppConfig.lokiUrl;
  final auth = AppConfig.lokiBasicAuth;
  // Grafana Cloud (and any sane Loki) requires auth. Only enable remote
  // shipping when BOTH host and credentials are present — otherwise a dev
  // build (URL defaulted but no token) would spam failing/unauthenticated
  // pushes. Without auth we fall back to local-only console logging.
  final config = (host.isEmpty || auth.isEmpty)
      ? null
      : LokiConfig(
          host: host,
          labels: {
            'app': 'kawai',
            'env': kReleaseMode ? 'production' : 'development',
            'platform': _platformLabel,
          },
          basicAuth: auth,
          batching: true,
          interval: 10,
          timeout: 5000,
          clearOnError: true,
          replaceTimestamp: true,
        );

  return LokiLogger(
    name: 'kawai',
    config: config,
    printer: PrettyPrinter(
      methodCount: 0,
      errorMethodCount: 8,
      lineLength: 100,
      colors: true,
      printEmojis: true,
      printTime: true,
    ),
  );
}

String get _platformLabel {
  if (kIsWeb) return 'web';
  if (Platform.isIOS) return 'ios';
  if (Platform.isAndroid) return 'android';
  if (Platform.isMacOS) return 'macos';
  if (Platform.isWindows) return 'windows';
  if (Platform.isLinux) return 'linux';
  return 'unknown';
}
