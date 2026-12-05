import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/models/call_models.dart';

/// Glassmorphic incoming call dialog returning `true` on Accept, `false` on Decline.
Future<bool?> showIncomingCallDialog(
  BuildContext context, {
  required IncomingCallInvite invite,
}) {
  final lang = languageByCode(invite.callerLanguage);
  final isVideo = invite.callType == CallType.video;

  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) {
      final theme = Theme.of(dialogCtx);
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: GlassCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.cyan.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                      size: 16,
                      color: AppColors.cyan,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isVideo ? 'Incoming Video Call' : 'Incoming Voice Call',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.cyan,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              CircleAvatar(
                radius: 40,
                backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                backgroundImage: invite.callerAvatarUrl != null &&
                        invite.callerAvatarUrl!.isNotEmpty
                    ? CachedNetworkImageProvider(invite.callerAvatarUrl!)
                    : null,
                child: invite.callerAvatarUrl == null ||
                        invite.callerAvatarUrl!.isEmpty
                    ? Text(
                        invite.callerName.isNotEmpty
                            ? invite.callerName[0].toUpperCase()
                            : 'E',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.cyan,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              Text(
                invite.callerName,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                '${lang.flag} ${lang.name} • Live AI Subtitles Ready',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.rose,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.of(dialogCtx).pop(false),
                      icon: const Icon(Icons.call_end_rounded),
                      label: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.emerald,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.of(dialogCtx).pop(true),
                      icon: Icon(
                        isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                      ),
                      label: const Text('Accept'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
