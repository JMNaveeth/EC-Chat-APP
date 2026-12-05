import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/models/call_models.dart';

/// Animated live subtitle overlay showing translated text, italic original,
/// and sub-200ms P2P / Relay latency badge.
class LiveSubtitleOverlay extends StatelessWidget {
  const LiveSubtitleOverlay({
    super.key,
    required this.subtitle,
  });

  final CallSubtitleEntry? subtitle;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: subtitle == null
          ? const SizedBox.shrink()
          : Padding(
              key: ValueKey(subtitle!.id),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                borderRadius: 16,
                backgroundColor: AppColors.darkGlassSurface,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${subtitle!.sourceLang.toUpperCase()} → ${subtitle!.targetLang.toUpperCase()}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.cyan,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.emerald.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${subtitle!.viaDataChannel ? 'P2P' : 'Relay'} • ${subtitle!.latencyMs} ms',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle!.translatedText,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkTextPrimary,
                      ),
                    ),
                    if (subtitle!.originalText.trim() !=
                        subtitle!.translatedText.trim()) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!.originalText,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                          color: AppColors.darkTextSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

/// Slide-up sheet showing full bilingual transcript history for the active call.
Future<void> showTranscriptHistorySheet(
  BuildContext context,
  List<CallSubtitleEntry> entries,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        expand: false,
        builder: (_, scrollCtrl) {
          return Column(
            children: [
              const SizedBox(height: 12),
              Text(
                'Live Transcript History (${entries.length})',
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: entries.isEmpty
                    ? const Center(
                        child: Text('Speak during the call to capture subtitles.'),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.all(16),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, index) {
                          final item = entries[index];
                          final time = DateFormat('HH:mm:ss')
                              .format(item.sentAt.toLocal());
                          return GlassCard(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item.sourceLang.toUpperCase()} → ${item.targetLang.toUpperCase()} • $time (${item.latencyMs} ms)',
                                  style: Theme.of(sheetCtx)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(color: AppColors.cyan),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.translatedText,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.originalText,
                                  style: Theme.of(sheetCtx)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontStyle: FontStyle.italic),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      );
    },
  );
}
