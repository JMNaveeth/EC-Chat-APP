import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_conversation.dart';
import '../../domain/models/chat_message.dart';
import '../providers/chat_room_notifier.dart';
import 'attachment_sheet.dart';

/// AppBar for [ChatRoomScreen] displaying peer avatar and live typing/online status.
class ChatRoomAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatRoomAppBar({
    super.key,
    required this.peerName,
    required this.conversation,
    required this.isPeerTyping,
    this.onVoiceCall,
    this.onVideoCall,
  });

  final String peerName;
  final ChatConversation? conversation;
  final bool isPeerTyping;
  final VoidCallback? onVoiceCall;
  final VoidCallback? onVideoCall;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  String _subtitle() {
    if (isPeerTyping) return 'typing…';
    final convo = conversation;
    if (convo == null) return 'Online';
    if (convo.peerIsOnline) return 'Online';
    if (convo.peerLastSeen != null) {
      return 'Last seen ${DateFormat('HH:mm').format(convo.peerLastSeen!.toLocal())}';
    }
    return 'Offline';
  }

  @override
  Widget build(BuildContext context) {
    final convo = conversation;
    return AppBar(
      titleSpacing: 0,
      title: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
            backgroundImage: convo?.peerAvatarUrl != null &&
                    convo!.peerAvatarUrl!.isNotEmpty
                ? CachedNetworkImageProvider(convo.peerAvatarUrl!)
                : null,
            child: convo?.peerAvatarUrl == null ||
                    convo!.peerAvatarUrl!.isEmpty
                ? Text(convo?.initials ?? 'EC')
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  peerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _subtitle(),
                  style: TextStyle(
                    fontSize: 12,
                    color: isPeerTyping
                        ? AppColors.cyan
                        : (convo?.peerIsOnline ?? false)
                            ? AppColors.emerald
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (onVoiceCall != null)
          IconButton(
            tooltip: 'Voice call',
            onPressed: onVoiceCall,
            icon: const Icon(Icons.call_rounded),
          ),
        if (onVideoCall != null)
          IconButton(
            tooltip: 'Video call',
            onPressed: onVideoCall,
            icon: const Icon(Icons.videocam_rounded),
          ),
      ],
    );
  }
}

/// Floating/inline date divider chip (`Today`, `Yesterday`, `MMM d, yyyy`).
class ChatDateChip extends StatelessWidget {
  const ChatDateChip({super.key, required this.label});

  final String label;

  static String formatDayLabel(DateTime utcDate) {
    final local = utcDate.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d, yyyy').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Opens the attachment sheet wired to [ChatRoomNotifier].
void openChatRoomAttachments({
  required BuildContext context,
  required ChatRoomNotifier notifier,
  required String peerName,
  required void Function(String) onError,
}) {
  showAttachmentSheet(
    context,
    callbacks: AttachmentCallbacks(
      onImagePicked: (bytes, localPath) => notifier.sendMessage(
        content: '',
        type: MessageType.image,
        peerName: peerName,
        mediaBytes: bytes,
        localPath: localPath,
      ),
      onFilePicked: (bytes, name, size, localPath) => notifier.sendMessage(
        content: name,
        type: MessageType.file,
        peerName: peerName,
        mediaBytes: bytes,
        localPath: localPath,
        extraMetadata: {'file_name': name, 'file_size': size},
      ),
      onLocationPicked: (lat, lng, label) => notifier.sendMessage(
        content: label,
        type: MessageType.location,
        peerName: peerName,
        extraMetadata: {
          'latitude': lat,
          'longitude': lng,
          'location_label': label,
        },
      ),
      onContactPicked: (name, phone) => notifier.sendMessage(
        content: '$name ($phone)',
        type: MessageType.contact,
        peerName: peerName,
        extraMetadata: {'contact_name': name, 'contact_phone': phone},
      ),
      onError: onError,
    ),
  );
}
