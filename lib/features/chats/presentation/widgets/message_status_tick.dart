import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_message.dart';

/// Delivery and read receipt indicator (`⏱️`, `✓`, `✓✓`, cyan `✓✓`).
class MessageStatusTick extends StatelessWidget {
  const MessageStatusTick({
    super.key,
    required this.status,
    this.size = 15,
  });

  final MessageStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    switch (status) {
      case MessageStatus.sending:
        return Icon(
          Icons.schedule_rounded,
          size: size,
          color: mutedColor,
        );
      case MessageStatus.sent:
        return Icon(
          Icons.check_rounded,
          size: size,
          color: mutedColor,
        );
      case MessageStatus.delivered:
        return Icon(
          Icons.done_all_rounded,
          size: size,
          color: mutedColor,
        );
      case MessageStatus.read:
        return Icon(
          Icons.done_all_rounded,
          size: size,
          color: AppColors.cyan,
        );
    }
  }
}
