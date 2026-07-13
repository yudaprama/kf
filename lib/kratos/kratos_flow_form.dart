import 'package:flutter/material.dart';

import 'kratos_models.dart';

/// Renders a Kratos flow's UI nodes as a Flutter form and collects the values.
///
/// This is the idiomatic way to consume Kratos: rather than hard-coding fields,
/// we render exactly what the flow returns (text inputs, hidden values, submit
/// buttons) and surface Kratos' own validation/credential messages. That means
/// server-side changes (new traits, extra methods) flow through automatically.
class KratosFlowForm extends StatefulWidget {
  const KratosFlowForm({
    super.key,
    required this.flow,
    required this.onSubmit,
    this.submitting = false,
  });

  final KratosFlow flow;

  /// Invoked with the full submit payload (all input values plus the pressed
  /// button's `name: value`, e.g. `method: password`).
  final void Function(Map<String, dynamic> values) onSubmit;

  final bool submitting;

  @override
  State<KratosFlowForm> createState() => _KratosFlowFormState();
}

class _KratosFlowFormState extends State<KratosFlowForm> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant KratosFlowForm old) {
    super.didUpdateWidget(old);
    // Re-sync when Kratos hands back an updated flow (e.g. after a 400) so
    // freshly issued hidden values (like a new flow token) are kept.
    if (old.flow.id != widget.flow.id) _syncControllers();
  }

  void _syncControllers() {
    for (final node in widget.flow.ui.nodes) {
      if (!node.isInput || node.isHidden || node.isSubmit) continue;
      final c = _controllers.putIfAbsent(node.name, () => TextEditingController());
      final v = node.value;
      if (v is String && c.text.isEmpty) c.text = v;
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _collect({String? buttonName, dynamic buttonValue}) {
    final values = <String, dynamic>{};
    for (final node in widget.flow.ui.nodes) {
      if (!node.isInput) continue;
      if (node.isSubmit) continue;
      if (node.isHidden) {
        if (node.value != null) values[node.name] = node.value;
      } else {
        values[node.name] = _controllers[node.name]?.text ?? '';
      }
    }
    if (buttonName != null) values[buttonName] = buttonValue;
    return values;
  }

  void _submit(KratosNode button) {
    // OIDC buttons don't use the text fields, so skip form validation (otherwise
    // empty email/password `required` checks would block social sign-in).
    if (button.group != 'oidc' && !_formKey.currentState!.validate()) return;
    widget.onSubmit(_collect(buttonName: button.name, buttonValue: button.value));
  }

  @override
  Widget build(BuildContext context) {
    final ui = widget.flow.ui;
    final theme = Theme.of(context);
    final children = <Widget>[];

    // Flow-level messages (e.g. "The provided credentials are invalid.").
    for (final m in ui.messages) {
      children.add(_MessageBanner(message: m));
    }

    for (final node in ui.nodes) {
      if (!node.isInput || node.isHidden) continue;

      if (node.isSubmit) {
        final isOidc = node.group == 'oidc';
        final label = node.label ?? _defaultButtonLabel(node);
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            width: double.infinity,
            child: isOidc
                ? OutlinedButton(
                    onPressed: widget.submitting ? null : () => _submit(node),
                    child: Text(label),
                  )
                : FilledButton(
                    onPressed: widget.submitting ? null : () => _submit(node),
                    child: widget.submitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(label),
                  ),
          ),
        ));
        continue;
      }

      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TextFormField(
          controller: _controllers[node.name],
          enabled: !node.disabled && !widget.submitting,
          obscureText: node.isPassword,
          keyboardType: _keyboardFor(node),
          autocorrect: false,
          enableSuggestions: !node.isPassword,
          decoration: InputDecoration(
            labelText: node.label ?? node.name,
            border: const OutlineInputBorder(),
            errorText: _nodeError(node),
          ),
          validator: (v) {
            if (node.required && (v == null || v.trim().isEmpty)) {
              return '${node.label ?? node.name} is required';
            }
            return null;
          },
        ),
      ));
    }

    if (children.isEmpty) {
      children.add(Text('Nothing to show.', style: theme.textTheme.bodyMedium));
    }

    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  String? _nodeError(KratosNode node) {
    for (final m in node.messages) {
      if (m.isError) return m.text;
    }
    return null;
  }

  TextInputType _keyboardFor(KratosNode node) {
    if (node.inputType == 'email' || node.name.endsWith('email')) {
      return TextInputType.emailAddress;
    }
    return TextInputType.text;
  }

  String _defaultButtonLabel(KratosNode node) {
    if (node.group == 'oidc') {
      final v = node.value;
      return 'Continue with ${v is String ? _capitalize(v) : "provider"}';
    }
    return 'Submit';
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({required this.message});
  final KratosMessage message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = message.isError ? scheme.errorContainer : scheme.surfaceContainerHighest;
    final fg = message.isError ? scheme.onErrorContainer : scheme.onSurface;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Icon(message.isError ? Icons.error_outline : Icons.info_outline, size: 20, color: fg),
          const SizedBox(width: 8),
          Expanded(child: Text(message.text, style: TextStyle(color: fg))),
        ],
      ),
    );
  }
}
