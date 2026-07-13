import 'package:flutter/material.dart';

import '../kratos/auth_controller.dart';
import '../kratos/kratos_client.dart';
import '../kratos/kratos_flow_form.dart';
import '../kratos/kratos_models.dart';
import '../kratos/oidc.dart';

/// Registration via a Kratos native flow. Because kratos.yaml runs the
/// `session` hook after password registration, a successful submit returns a
/// session token and logs the user straight in.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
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
      final flow = await _client.createRegistrationFlow();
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
          : await _client.submitRegistration(_flow!, values);
      if (success.sessionToken.isEmpty) {
        // No session hook (e.g. verification required first) — send to login.
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account created. Please sign in.')),
        );
        Navigator.of(context).pop();
        return;
      }
      await widget.auth.onAuthenticated(success);
    } on KratosFlowError catch (e) {
      if (!mounted) return;
      setState(() => _flow = e.flow);
    } on KratosException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      _startFlow();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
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
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 48),
          const SizedBox(height: 12),
          Text(_fatalError!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: _startFlow, child: const Text('Retry')),
        ],
      );
    }
    if (_flow == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return KratosFlowForm(flow: _flow!, submitting: _submitting, onSubmit: _submit);
  }
}
