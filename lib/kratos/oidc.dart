import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../config.dart';
import 'kratos_client.dart';
import 'kratos_models.dart';

/// Drives the native OIDC (social sign-in) handshake end-to-end:
///
///   1. POST the OIDC method → Kratos 422 with `redirect_browser_to`.
///   2. Open that URL in ASWebAuthenticationSession / Custom Tabs and wait for
///      the `kawai://oidc-callback?code=...` deep link.
///   3. Exchange `session_token_exchange_code` (init) + `code` (return_to) for a
///      session token at `/sessions/token-exchange`.
///
/// [values] must identify the provider, e.g. `{'provider': 'google'}` — the
/// value produced when the user taps an OIDC button in [KratosFlowForm].
Future<KratosLoginSuccess> completeOidc({
  required KratosClient client,
  required KratosFlow flow,
  required Map<String, dynamic> values,
}) async {
  if (flow.sessionTokenExchangeCode.isEmpty) {
    throw KratosException('This flow is not set up for native social sign-in.');
  }

  // Kratos infers the method from `provider`, but send it explicitly too.
  final body = {'method': 'oidc', ...values};
  final redirectUrl = await client.submitOidc(flow, body);

  final String callback;
  try {
    callback = await FlutterWebAuth2.authenticate(
      url: redirectUrl,
      callbackUrlScheme: AppConfig.oidcCallbackScheme,
    );
  } on PlatformException catch (e) {
    throw KratosException(
      e.code == 'CANCELED' ? 'Social sign-in was cancelled.' : 'Browser sign-in failed.',
    );
  }

  final code = Uri.parse(callback).queryParameters['code'];
  if (code == null || code.isEmpty) {
    throw KratosException('Social sign-in did not return a code.');
  }

  return client.exchangeToken(
    initCode: flow.sessionTokenExchangeCode,
    returnToCode: code,
  );
}
