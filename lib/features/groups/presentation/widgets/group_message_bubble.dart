import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../chats/domain/models/chat_message.dart';
import '../../../chats/presentation/widgets/bilingual_text_view.dart';
import '../../domain/models/group_models.dart';

/// Multilingual group chat bubble displaying sender name, sender language flag,
/// translated primary text with `"Show original"` pill, and timestamp.
class GroupMessageBubble extends StatelessWidget {
  const GroupMessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.onLongPress,
  });

  final GroupMessage message;
  final bool isMine;
  final VoidCallback onLongPress;

  static const List<Color> _senderPalette = [
    AppColors.cyan,
    AppColors.emerald,
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFFA78BFA),
  ];

  Color _senderColor(String senderId) {
    final hash = senderId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return _senderPalette[hash % _senderPalette.length];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final timeStr = DateFormat('HH:mm').format(message.createdAt.toLocal());

    if (message.type == MessageType.system) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            message.content,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final bubbleColor = isMine
        ? (isDark
            ? AppColors.indigo.withValues(alpha: 0.42)
            : AppColors.cyan.withValues(alpha: 0.18))
        : (isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.9)
            : Colors.white);
    final senderLang = languageByCode(message.senderLanguage);

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isMine ? 16 : 4),
                bottomRight: Radius.circular(isMine ? 4 : 16),
              ),
              border: Border.all(
                color: isMine
                    ? AppColors.cyan.withValues(alpha: 0.35)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isMine) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          message.senderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: _senderColor(message.senderId),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${senderLang.flag} ${senderLang.code.toUpperCase()}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                BilingualTextView.raw(
                  originalText: message.content,
                  translatedText: message.translatedText,
                  sourceLang: message.sourceLang ?? message.senderLanguage,
                  targetLang: message.targetLang,
                  isAi: message.translationProvider == 'gemini',
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Text(
                    timeStr,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
