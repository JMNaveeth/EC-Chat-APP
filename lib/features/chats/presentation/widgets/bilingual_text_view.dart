import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_message.dart';

/// Displays translated text as primary content with a subtle collapsible
/// `"TA → EN · Show original"` toggle pill underneath.
class BilingualTextView extends StatefulWidget {
  const BilingualTextView({
    super.key,
    required ChatMessage this.message,
  })  : originalText = null,
        translatedText = null,
        sourceLang = null,
        targetLang = null,
        isAi = false;

  const BilingualTextView.raw({
    super.key,
    required String this.originalText,
    this.translatedText,
    this.sourceLang,
    this.targetLang,
    this.isAi = false,
  }) : message = null;

  final ChatMessage? message;
  final String? originalText;
  final String? translatedText;
  final String? sourceLang;
  final String? targetLang;
  final bool isAi;

  @override
  State<BilingualTextView> createState() => _BilingualTextViewState();
}

class _BilingualTextViewState extends State<BilingualTextView> {
  bool _showOriginal = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final msg = widget.message;
    final originalText =
        msg != null ? msg.translatableSourceText : (widget.originalText ?? '');
    final translatedText = msg != null ? msg.translatedText : widget.translatedText;
    final hasTranslation = translatedText != null &&
        translatedText.trim().isNotEmpty &&
        translatedText.trim() != originalText.trim();

    if (!hasTranslation) {
      return Text(originalText, style: theme.textTheme.bodyMedium);
    }

    final src =
        ((msg != null ? msg.sourceLang : widget.sourceLang) ?? 'auto').toUpperCase();
    final dst =
        ((msg != null ? msg.targetLang : widget.targetLang) ?? 'en').toUpperCase();
    final isAi = msg != null ? msg.translationProvider == 'gemini' : widget.isAi;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(translatedText, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => setState(() => _showOriginal = !_showOriginal),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isAi) ...[
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 11,
                    color: AppColors.cyan,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '$src → $dst · ${_showOriginal ? 'Hide original' : 'Show original'}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    color: AppColors.cyan,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_showOriginal) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              originalText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
