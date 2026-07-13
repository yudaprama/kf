import 'package:flutter/material.dart';

import 'kratos/auth_controller.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';

void main() {
  runApp(const KawaiApp());
}

class KawaiApp extends StatefulWidget {
  const KawaiApp({super.key});

  @override
  State<KawaiApp> createState() => _KawaiAppState();
}

class _KawaiAppState extends State<KawaiApp> {
  late final AuthController _auth;

  @override
  void initState() {
    super.initState();
    _auth = AuthController();
    // Validate any stored session token against Kratos on launch.
    _auth.bootstrap();
  }

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kawai',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: AuthGate(auth: _auth),
    );
  }
}

/// Switches between the splash, login, and home screens based on the current
/// [AuthController] status.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        switch (auth.status) {
          case AuthStatus.unknown:
            return const _Splash();
          case AuthStatus.authenticated:
            return HomeScreen(auth: auth);
          case AuthStatus.unauthenticated:
            return LoginScreen(auth: auth);
        }
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
