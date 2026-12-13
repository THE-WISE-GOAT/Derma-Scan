// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../data/notifiers.dart';
import '../../data/profile_store.dart';
import '../../data/scan_repository.dart';
import '../../models/chat_message.dart';
import '../../models/scan_record.dart';
import '../../modules/formatters.dart';
import '../../services/api_service.dart';
import '../widgets/ui_kit.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ScanRepository _repository = ScanRepository.instance;
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  final List<ChatMessage> _messages = [];
  ScanRecord? _scan;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    activeScan.addListener(_handleContextChange);
    _loadConversation();
  }

  @override
  void dispose() {
    activeScan.removeListener(_handleContextChange);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _handleContextChange() {
    _loadConversation();
  }

  Future<void> _loadConversation() async {
    final scan = activeScan.value;
    setState(() {
      _scan = scan;
      _loading = true;
      _error = null;
    });

    try {
      final messages = await _repository.loadMessages(scanId: scan?.id);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(messages);
        _loading = false;
      });
      _scrollToEnd();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not open the saved chat on this device.';
      });
    }
  }

  String get _systemPrompt {
    final buffer = StringBuffer(
      'You are a careful skin care and dermatology assistant inside the '
      'DermaScan app. Answer only questions about skin, acne, pigmentation, '
      'rashes, scars, sun protection and skin care routines. If the question '
      'is outside this topic, politely say you can only help with skin. '
      'Use short, clear sentences and simple words. You may use short '
      'markdown lists. Do not give a medical diagnosis and do not prescribe '
      'medicine. Tell the user to see a dermatologist when the problem is '
      'serious or does not improve.',
    );
    final profileContext = ProfileStore.profile.value.promptContext;
    if (profileContext.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('The user shared this skin profile:')
        ..writeln(profileContext)
        ..writeln(
          'Use the profile for general advice only. Never diagnose or '
          'prescribe medicine.',
        );
    }
    final scan = _scan;
    if (scan != null) {
      buffer
        ..writeln()
        ..writeln('Context from the user\'s latest scan on this device:')
        ..writeln(scan.contextSummary)
        ..writeln(
          'The scan is an automated estimate, not a diagnosis. Refer to it '
          'only as context.',
        );
    }
    return buffer.toString();
  }

  List<String> get _suggestions {
    final scan = _scan;
    if (scan != null && scan.conditions.isNotEmpty) {
      final first = prettyLabel(scan.conditions.first);
      return [
        'How can I treat $first?',
        'What makes $first worse?',
        'Which products should I avoid?',
        'When should I see a dermatologist?',
      ];
    }
    return [
      'How do I build a simple skin care routine?',
      'How can I reduce acne breakouts?',
      'Which sunscreen suits oily skin?',
      'How do I fade dark spots?',
    ];
  }

  Future<void> _send([String? preset]) async {
    if (_sending) return;
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;

    _input.clear();
    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final message = ChatMessage(
        scanId: _scan?.id,
        role: 'user',
        content: text,
        createdAt: DateTime.now(),
      );
      final saved = await _repository.addMessage(message);
      if (!mounted) return;
      setState(() => _messages.add(saved));
      _scrollToEnd();
      await _requestReply();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Could not save your message on this device.';
      });
    }
  }

  Future<void> _requestReply() async {
    if (_messages.isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final payload = <Map<String, String>>[
        {'role': 'system', 'content': _systemPrompt},
        for (final message in _messages)
          {'role': message.role, 'content': message.content},
      ];

      final reply = await ApiService.chat(messages: payload);
      final message = ChatMessage(
        scanId: _scan?.id,
        role: 'assistant',
        content: reply,
        createdAt: DateTime.now(),
      );
      final saved = await _repository.addMessage(message);
      if (!mounted) return;
      setState(() => _messages.add(saved));
      _scrollToEnd();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The assistant could not answer. Try again.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _retry() async {
    if (_messages.isEmpty) {
      await _loadConversation();
      return;
    }
    await _requestReply();
  }

  Future<void> _clearChat() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Clear this chat?',
      message: 'This deletes the saved messages for this conversation.',
      confirmLabel: 'Clear',
    );
    if (!confirmed) return;
    await _repository.clearMessages(scanId: _scan?.id);
    await _loadConversation();
  }

  void _clearContext() {
    activeScan.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Skin assistant'),
            if (_scan != null)
              Text(
                'About your scan from ${relativeDay(_scan!.createdAt)}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
              ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Chat options',
            onSelected: (value) {
              if (value == 'clear') _clearChat();
              if (value == 'context') _clearContext();
            },
            itemBuilder: (context) => [
              if (_scan != null)
                const PopupMenuItem(
                  value: 'context',
                  child: Text('Start a new chat'),
                ),
              const PopupMenuItem(
                value: 'clear',
                child: Text('Clear this chat'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_scan != null) _ContextBanner(scan: _scan!, onClose: _clearContext),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? _WelcomeView(
                        suggestions: _suggestions,
                        onSuggestion: _send,
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) =>
                            _MessageBubble(message: _messages[index]),
                      ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: ErrorCard(
                message: _error!,
                onRetry: _sending ? null : _retry,
              ),
            ),
          if (_sending)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Assistant is typing...',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          _InputBar(
            controller: _input,
            enabled: !_sending,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _ContextBanner extends StatelessWidget {
  final ScanRecord scan;
  final VoidCallback onClose;

  const _ContextBanner({required this.scan, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Icon(Icons.assignment_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Linked to scan: ${scan.conditionLabel}',
                  style: textTheme.labelLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Severity ${scan.severity.round()}/100 '
                  '(${scan.tierLabel}) - ${relativeDay(scan.createdAt)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove scan context',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _WelcomeView extends StatelessWidget {
  final List<String> suggestions;
  final ValueChanged<String> onSuggestion;

  const _WelcomeView({
    required this.suggestions,
    required this.onSuggestion,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      children: [
        EmptyState(
          icon: Icons.forum_outlined,
          title: 'Ask about your skin',
          message: 'I can explain your scan result and give general skin care '
              'advice. I cannot diagnose or prescribe medicine.',
        ),
        const SizedBox(height: 8),
        Text(
          'Try one of these',
          style: textTheme.labelLarge?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: suggestions
              .map(
                (text) => ActionChip(
                  label: Text(text),
                  onPressed: () => onSuggestion(text),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isUser = message.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? scheme.primary
              : scheme.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
          border: isUser
              ? null
              : Border.all(color: scheme.outline.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isUser)
              Text(
                message.content,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onPrimary,
                  height: 1.45,
                ),
              )
            else
              MarkdownBody(
                data: message.content,
                selectable: true,
                styleSheet: MarkdownStyleSheet.fromTheme(
                  Theme.of(context),
                ).copyWith(
                  p: textTheme.bodyMedium?.copyWith(height: 1.5),
                  listBullet: textTheme.bodyMedium,
                  h1: textTheme.titleMedium,
                  h2: textTheme.titleMedium,
                  h3: textTheme.titleSmall,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              formatTime(message.createdAt),
              style: textTheme.labelSmall?.copyWith(
                color: isUser
                    ? scheme.onPrimary.withValues(alpha: 0.7)
                    : scheme.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String?> onSend;

  const _InputBar({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(color: scheme.outline.withValues(alpha: 0.3)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Ask about your skin...',
                ),
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) onSend(null);
                },
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              onPressed: enabled ? () => onSend(null) : null,
              icon: const Icon(Icons.arrow_upward_rounded),
              tooltip: 'Send',
            ),
          ],
        ),
      ),
    );
  }
}
