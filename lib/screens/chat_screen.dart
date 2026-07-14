import 'package:flutter/material.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';

import '../agent/chat_controller.dart';
import '../kratos/auth_controller.dart';
import 'conversations_screen.dart';
import 'home_screen.dart';

/// The authenticated landing screen: a streaming chat against the agent
/// orchestrator. Auth rides as the Kratos session token (X-Session-Token) —
/// handled inside AgentClient.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatController _chat;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _chat = ChatController(auth: widget.auth);
    _chat.addListener(_onChange);
  }

  void _onChange() {
    // Surface errors as a snackbar, then keep the view pinned to the latest.
    final err = _chat.error;
    if (err != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
      _chat.error = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _chat.removeListener(_onChange);
    _chat.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty || _chat.sending) return;
    _input.clear();
    _chat.send(text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kawai'),
        leading: IconButton(
          tooltip: 'Conversations',
          icon: const Icon(Icons.menu),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ConversationsScreen(chat: _chat)),
          ),
        ),
        actions: [
          if (_chat.messages.isNotEmpty)
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _chat.sending ? null : _chat.newChat,
            ),
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => HomeScreen(auth: widget.auth)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: AnimatedBuilder(
                animation: _chat,
                builder: (context, _) {
                  if (_chat.loading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (_chat.messages.isEmpty) return const _EmptyState();
                  return ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _chat.messages.length,
                    itemBuilder: (context, i) =>
                        _Bubble(message: _chat.messages[i]),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            _Composer(
              controller: _input,
              onSend: _send,
              chat: _chat,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline,
              size: 48, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text('Ask the agent anything',
              style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.isUser;
    final bg = isUser ? scheme.primary : scheme.surfaceContainerHighest;
    final fg = isUser ? scheme.onPrimary : scheme.onSurface;
    final empty = message.content.isEmpty;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: empty
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            // User turns are plain text (typed as-is, on the primary color).
            // Assistant turns are rendered as markdown — the content string grows
            // as tokens stream in, and SmoothMarkdown re-parses it each rebuild
            // (its parse cache keeps that cheap). It's a pure renderer, so it
            // doesn't fight the streaming our ChatController already drives.
            : isUser
                ? SelectableText(message.content, style: TextStyle(color: fg))
                : SmoothMarkdown(
                    data: message.content,
                    selectable: true,
                    styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)),
                  ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.onSend,
    required this.chat,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final ChatController chat;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: chat,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: const InputDecoration(
                    hintText: 'Message',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              chat.sending
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton.filled(
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: onSend,
                    ),
            ],
          ),
        );
      },
    );
  }
}
