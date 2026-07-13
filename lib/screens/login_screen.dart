import 'package:flutter/material.dart';

import '../kratos/auth_controller.dart';
import '../kratos/kratos_client.dart';
import '../kratos/kratos_flow_form.dart';
import '../kratos/kratos_models.dart';
import '../kratos/oidc.dart';
import 'register_screen.dart';

/// Email/password (and whatever else the flow returns) login via a Kratos
/// native flow.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  KratosClient get _client => widget.auth.client;

  KratosFlow? _flow;
  String? _fatalError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _startFlow();
  }

  Future<void> _startFlow() async {
    setState(() {
      _flow = null;
      _fatalError = null;
    });
    try {
      final flow = await _client.createLoginFlow();
      if (mounted) setState(() => _flow = flow);
    } on KratosException catch (e) {
      if (mounted) setState(() => _fatalError = e.message);
    }
  }

  Future<void> _submit(Map<String, dynamic> values) async {
    final isOidc = values.containsKey('provider');
    setState(() => _submitting = true);
    try {
      final success = isOidc
          ? await completeOidc(client: _client, flow: _flow!, values: values)
          : await _client.submitLogin(_flow!, values);
      await widget.auth.onAuthenticated(success);
      // AuthController notifies listeners → AuthGate swaps to Home.
    } on KratosFlowError catch (e) {
      if (!mounted) return;
      setState(() => _flow = e.flow); // re-render with Kratos' messages
    } on KratosException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      _startFlow(); // flow likely expired — restart
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _buildBody(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_fatalError != null) {
      return _ErrorRetry(message: _fatalError!, onRetry: _startFlow);
    }
    if (_flow == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Welcome back', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 24),
        KratosFlowForm(flow: _flow!, submitting: _submitting, onSubmit: _submit),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => RegisterScreen(auth: widget.auth),
                  )),
          child: const Text("Don't have an account? Sign up"),
        ),
      ],
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off, size: 48),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}
