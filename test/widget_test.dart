// Smoke test: the app boots into the auth gate and shows the splash spinner
// while any stored session token is validated against Kratos.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kawai/main.dart';

void main() {
  testWidgets('App boots into the auth gate', (WidgetTester tester) async {
    await tester.pumpWidget(const KawaiApp());

    // On the first frame the AuthController status is `unknown` → splash.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
