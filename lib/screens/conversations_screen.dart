import 'package:flutter/material.dart';

import '../agent/chat_controller.dart';
import '../data/chat_store.dart';

/// The saved-conversation list (pREST `sessions`). Tapping a row loads it into
/// the chat transcript; the app bar starts a fresh chat. Swipe or use the menu
/// to delete. Pops back to [ChatScreen] once a selection is made.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key, required this.chat});

  final ChatController chat;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  late Future<List<Session>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.chat.loadSessions();
  }

  Future<void> _refresh() async {
    final f = widget.chat.loadSessions();
    setState(() => _future = f);
    await f;
  }

  void _open(Session s) {
    widget.chat.openSession(s);
    Navigator.of(context).pop();
  }

  void _startNew() {
    widget.chat.newChat();
    Navigator.of(context).pop();
  }

  Future<void> _delete(Session s) async {
    try {
      await widget.chat.removeSession(s.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete conversation.')),
        );
      }
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversations'),
        actions: [
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: _startNew,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<Session>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return _Message(
                icon: Icons.cloud_off_outlined,
                text: 'Could not load conversations.\nPull to retry.',
              );
            }
            final sessions = snap.data ?? const [];
            if (sessions.isEmpty) {
              return _Message(
                icon: Icons.forum_outlined,
                text: 'No conversations yet.\nStart a new chat to begin.',
              );
            }
            return ListView.separated(
              itemCount: sessions.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final s = sessions[i];
                return Dismissible(
                  key: ValueKey(s.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: Theme.of(context).colorScheme.errorContainer,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete_outline),
                  ),
                  onDismissed: (_) => _delete(s),
                  child: ListTile(
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: Text(
                      s.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: s.id == widget.chat.sessionId,
                    onTap: () => _open(s),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    // ListView so RefreshIndicator's pull-to-retry works even when empty.
    return ListView(
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.3),
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    );
  }
}
