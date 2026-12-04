import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/translation_result.dart';

/// Language selector bar (source <-> target) for [TranslationScreen].
class TranslationLanguageBar extends StatelessWidget {
  const TranslationLanguageBar({
    super.key,
    required this.source,
    required this.target,
    required this.onPickSource,
    required this.onPickTarget,
    required this.onSwap,
  });

  final AppLanguage source;
  final AppLanguage target;
  final VoidCallback onPickSource;
  final VoidCallback onPickTarget;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPickSource,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '${source.flag} ${source.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Swap languages',
            onPressed: onSwap,
            icon: const Icon(Icons.swap_horiz_rounded, color: AppColors.cyan),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPickTarget,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '${target.flag} ${target.name}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Output card displaying translated text, provider badge, and TTS playback.
class TranslationResultCard extends StatelessWidget {
  const TranslationResultCard({
    super.key,
    required this.target,
    required this.result,
    required this.onSpeak,
  });

  final AppLanguage target;
  final TranslationResult result;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${target.flag} ${target.name}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.cyan,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Chip(
                label: Text(result.provider.value.toUpperCase()),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            result.translatedText,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                tooltip: 'Speak translation',
                onPressed: onSpeak,
                icon: const Icon(Icons.volume_up_rounded),
              ),
              IconButton(
                tooltip: 'Copy translation',
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: result.translatedText),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Translation copied')),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
