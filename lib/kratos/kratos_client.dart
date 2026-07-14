import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../logging.dart';
import 'kratos_models.dart';

/// Recoverable flow error: Kratos rejected a submit (400) and handed back the
/// same flow with validation / credential messages. The UI should re-render
/// [flow] so the user sees the errors and can retry.
class KratosFlowError implements Exception {
  KratosFlowError(this.flow);
  final KratosFlow flow;

  /// First error message, if any — handy for a snackbar.
  String? get firstError {
    for (final m in flow.ui.messages) {
      if (m.isError) return m.text;
    }
    for (final n in flow.ui.nodes) {
      for (final m in n.messages) {
        if (m.isError) return m.text;
      }
    }
    return null;
  }
}

/// Non-recoverable error (flow expired, network, unexpected status). The caller
/// should typically restart the flow.
class KratosException implements Exception {
  KratosException(this.message);
  final String message;
  @override
  String toString() => 'KratosException: $message';
}

/// Thin client over the Ory Kratos public API using **native (API) flows**.
///
/// Native flows return JSON (no browser redirect) and, on success, a
/// `session_token` we store and replay as `X-Session-Token`.
class KratosClient {
  KratosClient({http.Client? httpClient, String? baseUrl})
      : _http = httpClient ?? http.Client(),
        _base = baseUrl ?? AppConfig.kratosUrl;

  final http.Client _http;
  final String _base;

  static const _jsonHeaders = {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  // --- Flow initialization -------------------------------------------------

  // Login & registration flows are created with the native social-sign-in
  // params so any OIDC button in the flow can be completed via the deep-link +
  // token-exchange dance. They're harmless for password submits (Kratos returns
  // the session token directly and ignores the exchange code).
  Future<KratosFlow> createLoginFlow({bool refresh = false}) =>
      _createFlow('login', query: {
        if (refresh) 'refresh': 'true',
        'return_session_token_exchange_code': 'true',
        'return_to': AppConfig.oidcCallbackUrl,
      });

  Future<KratosFlow> createRegistrationFlow() => _createFlow('registration', query: {
        'return_session_token_exchange_code': 'true',
        'return_to': AppConfig.oidcCallbackUrl,
      });

  Future<KratosFlow> createSettingsFlow(String sessionToken) =>
      _createFlow('settings', sessionToken: sessionToken);

  Future<KratosFlow> _createFlow(
    String kind, {
    Map<String, String>? query,
    String? sessionToken,
  }) async {
    final uri = Uri.parse('$_base/self-service/$kind/api').replace(
        queryParameters: (query != null && query.isNotEmpty) ? query : null);
    final res = await _http.get(uri, headers: {
      'Accept': 'application/json',
      'X-Session-Token': ?sessionToken,
    });
    if (res.statusCode != 200) {
      log.w('Kratos: start $kind flow failed (${res.statusCode})');
      throw KratosException('Failed to start $kind flow (${res.statusCode})');
    }
    log.d('Kratos: $kind flow started');
    return KratosFlow(_decode(res.body));
  }

  // --- Flow submission -----------------------------------------------------

  /// Submits a login flow. [values] must include `method` (e.g. `password`) and
  /// the relevant fields (`identifier`, `password`). Returns the session token.
  Future<KratosLoginSuccess> submitLogin(
    KratosFlow flow,
    Map<String, dynamic> values,
  ) async {
    final json = await _submit(flow.ui.action, values);
    return KratosLoginSuccess.fromJson(json);
  }

  /// Submits a registration flow. Returns the session token when the flow is
  /// configured with the `session` hook after registration (it is — see
  /// kratos.yaml `registration.after.password.hooks: [session]`).
  Future<KratosLoginSuccess> submitRegistration(
    KratosFlow flow,
    Map<String, dynamic> values,
  ) async {
    final json = await _submit(flow.ui.action, values);
    return KratosLoginSuccess.fromJson(json);
  }

  /// Submits a settings flow (profile / password update). Returns the updated
  /// flow (Kratos echoes it back on 200 for settings).
  Future<KratosFlow> submitSettings(
    KratosFlow flow,
    Map<String, dynamic> values,
    String sessionToken,
  ) async {
    final json = await _submit(flow.ui.action, values, sessionToken: sessionToken);
    return KratosFlow(json);
  }

  /// Submits an OIDC (social sign-in) method on a native flow. Kratos can't
  /// complete OAuth in-API, so it replies **422** with `redirect_browser_to` —
  /// the provider consent URL. Returns that URL for the caller to open in a
  /// browser/ASWebAuthenticationSession. [values] should carry the provider,
  /// e.g. `{'provider': 'google', 'method': 'oidc'}`.
  Future<String> submitOidc(KratosFlow flow, Map<String, dynamic> values) async {
    log.d('Kratos: submitting OIDC ${values['provider']}');
    final res = await _http.post(
      Uri.parse(flow.ui.action),
      headers: _jsonHeaders,
      body: jsonEncode(values),
    );
    if (res.statusCode == 422) {
      final url = _decode(res.body)['redirect_browser_to'] as String?;
      if (url == null || url.isEmpty) {
        log.w('Kratos: OIDC 422 missing redirect_browser_to');
        throw KratosException('Social sign-in did not return a redirect URL.');
      }
      log.i('Kratos: OIDC redirect obtained');
      return url;
    }
    // Already-linked identity may log in straight away (200) — but our UI
    // expects the redirect path, so treat anything else as an error/flow reset.
    if (res.statusCode == 400) {
      log.w('Kratos: OIDC submit rejected with flow error');
      throw KratosFlowError(KratosFlow(_decode(res.body)));
    }
    log.w('Kratos: OIDC submit failed (${res.statusCode})');
    throw KratosException('Social sign-in failed (${res.statusCode}).');
  }

  /// Redeems the two halves of the exchange code for a session token:
  /// [initCode] from the flow init, [returnToCode] (`code`) from the deep-link
  /// callback. See Ory native social sign-in.
  Future<KratosLoginSuccess> exchangeToken({
    required String initCode,
    required String returnToCode,
  }) async {
    final uri = Uri.parse('$_base/sessions/token-exchange').replace(
      queryParameters: {'init_code': initCode, 'return_to_code': returnToCode},
    );
    final res = await _http.get(uri, headers: {'Accept': 'application/json'});
    if (res.statusCode != 200) {
      log.w('Kratos: token exchange failed (${res.statusCode})');
      throw KratosException('Token exchange failed (${res.statusCode}).');
    }
    log.i('Kratos: token exchange succeeded');
    return KratosLoginSuccess.fromJson(_decode(res.body));
  }

  Future<Map<String, dynamic>> _submit(
    String action,
    Map<String, dynamic> values, {
    String? sessionToken,
  }) async {
    final res = await _http.post(
      Uri.parse(action),
      headers: {
        ..._jsonHeaders,
        'X-Session-Token': ?sessionToken,
      },
      body: jsonEncode(values),
    );
    if (res.statusCode == 200) return _decode(res.body);
    // 400: validation / credential errors — re-render the returned flow.
    if (res.statusCode == 400) {
      log.w('Kratos: submit rejected (${res.statusCode}), flow error');
      throw KratosFlowError(KratosFlow(_decode(res.body)));
    }
    // 410 / 404: flow expired or gone; 403: needs higher AAL / re-auth.
    if (res.statusCode == 410 || res.statusCode == 404) {
      log.w('Kratos: submit failed (${res.statusCode}), flow expired');
      throw KratosException('This form expired. Please try again.');
    }
    log.w('Kratos: submit failed (${res.statusCode})');
    throw KratosException('Request failed (${res.statusCode}).');
  }

  // --- Session -------------------------------------------------------------

  /// Returns the current session for [sessionToken], or null if it's invalid /
  /// expired (401).
  Future<KratosSession?> whoami(String sessionToken) async {
    final res = await _http.get(
      Uri.parse('$_base/sessions/whoami'),
      headers: {'Accept': 'application/json', 'X-Session-Token': sessionToken},
    );
    if (res.statusCode == 401) return null;
    if (res.statusCode != 200) {
      log.w('Kratos: whoami failed (${res.statusCode})');
      throw KratosException('whoami failed (${res.statusCode}).');
    }
    return KratosSession(_decode(res.body));
  }

  /// Revokes the session token server-side (native logout).
  Future<void> logout(String sessionToken) async {
    final res = await _http.delete(
      Uri.parse('$_base/self-service/logout/api'),
      headers: _jsonHeaders,
      body: jsonEncode({'session_token': sessionToken}),
    );
    // 204 = revoked. Anything else we ignore: we clear locally regardless.
    if (res.statusCode != 204 && res.statusCode != 200) {
      // Best-effort: token may already be invalid. Swallow.
    }
  }

  Map<String, dynamic> _decode(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (e, st) {
      log.e('Kratos: failed to decode response body', e, st);
      throw KratosException('Unexpected response from server.');
    }
  }

  void close() => _http.close();
}
