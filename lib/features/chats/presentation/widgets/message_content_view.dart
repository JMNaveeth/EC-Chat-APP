import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_message.dart';
import 'bilingual_text_view.dart';
import 'fullscreen_image_viewer.dart';
import 'voice_note_player.dart';

/// Type-specific renderer for text, images, voice notes, documents, locations, and contacts.
class MessageContentView extends StatelessWidget {
  const MessageContentView({
    super.key,
    required this.message,
    required this.isMine,
  });

  final ChatMessage message;
  final bool isMine;

  String _formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return 'Document';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open link.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    switch (message.type) {
      case MessageType.image:
        return _buildImage(context, theme);
      case MessageType.audio:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VoiceNotePlayer(
              mediaUrl: message.mediaUrl,
              localPath: message.localPath,
              durationMs: message.audioDurationMs,
              isMine: isMine,
            ),
            if (message.translatableSourceText.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              BilingualTextView(message: message),
            ],
          ],
        );
      case MessageType.file:
        return _buildFileCard(context, theme);
      case MessageType.location:
        return _buildLocationCard(context, theme);
      case MessageType.contact:
        return _buildContactCard(context, theme);
      case MessageType.text:
        return BilingualTextView(message: message);
      case MessageType.system:
        return Text(message.content, style: theme.textTheme.bodyMedium);
    }
  }

  Widget _buildImage(BuildContext context, ThemeData theme) {
    Widget preview;
    if (!kIsWeb &&
        message.localPath != null &&
        message.localPath!.isNotEmpty &&
        (message.mediaUrl == null || message.status == MessageStatus.sending)) {
      preview = Image.file(
        File(message.localPath!),
        width: 220,
        height: 180,
        fit: BoxFit.cover,
      );
    } else if (message.mediaUrl != null && message.mediaUrl!.isNotEmpty) {
      preview = CachedNetworkImage(
        imageUrl: message.mediaUrl!,
        width: 220,
        height: 180,
        fit: BoxFit.cover,
        placeholder: (_, _) => const SizedBox(
          width: 220,
          height: 180,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        errorWidget: (_, _, _) => const SizedBox(
          width: 220,
          height: 140,
          child: Center(child: Icon(Icons.broken_image_outlined)),
        ),
      );
    } else {
      preview = const SizedBox(
        width: 220,
        height: 140,
        child: Center(child: Icon(Icons.image_outlined, size: 36)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => FullscreenImageViewer(
                mediaUrl: message.mediaUrl,
                localPath: message.localPath,
                caption: message.content,
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              alignment: Alignment.center,
              children: [
                preview,
                if (message.status == MessageStatus.sending)
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (message.content.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(message.content, style: theme.textTheme.bodyMedium),
        ],
      ],
    );
  }

  Widget _buildFileCard(BuildContext context, ThemeData theme) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: message.mediaUrl != null
          ? () => _openUrl(context, message.mediaUrl!)
          : null,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.indigo.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.insert_drive_file_rounded, color: AppColors.cyan),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.fileName ?? 'Document',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    _formatBytes(message.fileSize),
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context, ThemeData theme) {
    final lat = message.latitude ?? 0;
    final lng = message.longitude ?? 0;
    final mapsUrl = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openUrl(context, mapsUrl),
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.indigo.withValues(alpha: 0.25),
              AppColors.cyan.withValues(alpha: 0.18),
            ],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.location_on_rounded, color: AppColors.rose, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.locationLabel ?? 'Shared Location',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactCard(BuildContext context, ThemeData theme) {
    final name = message.contactName ?? 'Contact';
    final phone = message.contactPhone ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        if (phone.isEmpty) return;
        await Clipboard.setData(ClipboardData(text: phone));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Copied $phone')),
          );
        }
      },
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.emerald.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.emerald,
              child: Icon(Icons.person_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (phone.isNotEmpty)
                    Text(phone, style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
