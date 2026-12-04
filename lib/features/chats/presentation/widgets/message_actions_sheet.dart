import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_conversation.dart';
import '../../domain/models/chat_message.dart';

/// Actions available from the long-press message bottom sheet.
enum MessageActionType {
  reply,
  copy,
  forward,
  smartAiRetranslate,
  deleteForMe,
  deleteForEveryone,
}

/// Result returned when the user picks an emoji reaction or a message action.
class MessageActionResult {
  const MessageActionResult({this.emoji, this.action});

  final String? emoji;
  final MessageActionType? action;
}

const List<String> _quickEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Long-press sheet with quick emoji reactions and Reply/Copy/Forward/Delete actions.
Future<MessageActionResult?> showMessageActionsSheet(
  BuildContext context, {
  required ChatMessage message,
  required bool isMine,
  bool showSmartAi = false,
}) {
  return showModalBottomSheet<MessageActionResult>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _quickEmojis.map((emoji) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => Navigator.of(sheetCtx).pop(
                      MessageActionResult(emoji: emoji),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(emoji, style: const TextStyle(fontSize: 26)),
                    ),
                  );
                }).toList(),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Reply'),
              onTap: () => Navigator.of(sheetCtx).pop(
                const MessageActionResult(action: MessageActionType.reply),
              ),
            ),
            if (message.content.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy'),
                onTap: () => Navigator.of(sheetCtx).pop(
                  const MessageActionResult(action: MessageActionType.copy),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.forward_rounded),
              title: const Text('Forward'),
              onTap: () => Navigator.of(sheetCtx).pop(
                const MessageActionResult(action: MessageActionType.forward),
              ),
            ),
            if (showSmartAi)
              ListTile(
                leading: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.cyan,
                ),
                title: const Text('Smart AI Re-translate (Gemini)'),
                onTap: () => Navigator.of(sheetCtx).pop(
                  const MessageActionResult(
                    action: MessageActionType.smartAiRetranslate,
                  ),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete for me'),
              onTap: () => Navigator.of(sheetCtx).pop(
                const MessageActionResult(action: MessageActionType.deleteForMe),
              ),
            ),
            if (isMine)
              ListTile(
                leading: const Icon(
                  Icons.delete_forever_rounded,
                  color: AppColors.rose,
                ),
                title: const Text(
                  'Delete for everyone',
                  style: TextStyle(color: AppColors.rose),
                ),
                onTap: () => Navigator.of(sheetCtx).pop(
                  const MessageActionResult(
                    action: MessageActionType.deleteForEveryone,
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// Dialog allowing the user to select a target conversation to forward a message.
Future<ChatConversation?> showForwardPickerDialog(
  BuildContext context, {
  required List<ChatConversation> conversations,
}) {
  return showDialog<ChatConversation>(
    context: context,
    builder: (dialogCtx) {
      return AlertDialog(
        title: const Text('Forward to'),
        content: SizedBox(
          width: double.maxFinite,
          child: conversations.isEmpty
              ? const Text('No conversations available.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: conversations.length,
                  itemBuilder: (_, index) {
                    final convo = conversations[index];
                    return ListTile(
                      leading: CircleAvatar(child: Text(convo.initials)),
                      title: Text(convo.peerName),
                      onTap: () => Navigator.of(dialogCtx).pop(convo),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
}
