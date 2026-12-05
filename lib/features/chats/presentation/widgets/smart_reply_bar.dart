import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../translation/data/smart_reply_service.dart';

/// Horizontal strip of 3 contextual Smart Reply chips shown above the composer
/// whenever the latest message is from the peer / another group member.
class SmartReplyBar extends ConsumerStatefulWidget {
  const SmartReplyBar({
    super.key,
    required this.lastIncomingText,
    required this.userLanguage,
    this.peerLanguage,
    required this.onSelectReply,
  });

  final String? lastIncomingText;
  final String userLanguage;
  final String? peerLanguage;
  final Future<void> Function(String reply) onSelectReply;

  @override
  ConsumerState<SmartReplyBar> createState() => _SmartReplyBarState();
}

class _SmartReplyBarState extends ConsumerState<SmartReplyBar> {
  List<SmartReplyOption> _options = const [];
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
  }

  @override
  void didUpdateWidget(covariant SmartReplyBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lastIncomingText != widget.lastIncomingText ||
        oldWidget.userLanguage != widget.userLanguage ||
        oldWidget.peerLanguage != widget.peerLanguage) {
      _loadSuggestions();
    }
  }

  Future<void> _loadSuggestions() async {
    final incoming = widget.lastIncomingText?.trim() ?? '';
    final token = ++_requestToken;
    if (incoming.isEmpty) {
      if (mounted) setState(() => _options = const []);
      return;
    }

    final suggestions =
        await ref.read(smartReplyServiceProvider).suggestReplies(
              lastIncomingMessage: incoming,
              userLanguage: widget.userLanguage,
              peerLanguage: widget.peerLanguage,
            );
    if (!mounted || token != _requestToken) return;
    setState(() => _options = suggestions);
  }

  @override
  Widget build(BuildContext context) {
    if (_options.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Container(
      height: 44,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.9),
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Smart Replies',
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 16,
              color: _options.first.provider == 'gemini'
                  ? AppColors.cyan
                  : AppColors.emerald,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _options.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final option = _options[index];
                return Center(
                  child: ActionChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: AppColors.indigo.withValues(alpha: 0.14),
                    side: BorderSide(
                      color: AppColors.cyan.withValues(alpha: 0.35),
                    ),
                    label: Text(
                      option.text,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () => unawaited(widget.onSelectReply(option.text)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
