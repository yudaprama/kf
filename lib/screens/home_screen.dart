import 'package:flutter/material.dart';

import '../kratos/auth_controller.dart';

/// Post-login landing screen: shows who you are (from the Kratos session) and
/// lets you sign out.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final session = auth.session;
    final email = session?.email ?? '—';
    final name = session?.name;
    final username = session?.username;
    final avatar = session?.avatar;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kawai'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundImage:
                    (avatar != null && avatar.isNotEmpty) ? NetworkImage(avatar) : null,
                child: (avatar == null || avatar.isEmpty)
                    ? Text(
                        (name?.isNotEmpty == true ? name! : email)
                            .characters
                            .first
                            .toUpperCase(),
                        style: const TextStyle(fontSize: 28),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
              Text(name ?? email,
                  style: Theme.of(context).textTheme.titleLarge),
              if (username != null) ...[
                const SizedBox(height: 4),
                Text('@$username',
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
              const SizedBox(height: 4),
              Text(email, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 24),
              Text('You are signed in with Ory Kratos.',
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will need to sign in again.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sign out')),
        ],
      ),
    );
    if (ok == true) await auth.logout();
  }
}
