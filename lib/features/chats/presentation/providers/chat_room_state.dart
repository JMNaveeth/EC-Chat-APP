import '../../domain/models/chat_message.dart';

/// Immutable state for a 1:1 [ChatRoomScreen].
class ChatRoomState {
  const ChatRoomState({
    this.messages = const [],
    this.isLoading = false,
    this.isPeerTyping = false,
    this.replyingTo,
    this.errorMessage,
  });

  final List<ChatMessage> messages;
  final bool isLoading;
  final bool isPeerTyping;
  final ChatMessage? replyingTo;
  final String? errorMessage;

  ChatRoomState copyWith({
    List<ChatMessage>? messages,
    bool? isLoading,
    bool? isPeerTyping,
    ChatMessage? replyingTo,
    bool clearReplyingTo = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChatRoomState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isPeerTyping: isPeerTyping ?? this.isPeerTyping,
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Sample messages shown in offline preview mode.
List<ChatMessage> buildPreviewRoomMessages(String userId, String peerId) {
  final now = DateTime.now().toUtc();
  return [
    ChatMessage(
      id: 'preview-msg-1',
      senderId: peerId,
      receiverId: userId,
      content: 'Welcome to EC Communication V2!',
      type: MessageType.text,
      status: MessageStatus.read,
      createdAt: now.subtract(const Duration(days: 1, hours: 2)),
    ),
    ChatMessage(
      id: 'preview-msg-2',
      senderId: userId,
      receiverId: peerId,
      content: 'வணக்கம்! Swipe right on me to reply or long-press to react.',
      type: MessageType.text,
      status: MessageStatus.read,
      createdAt: now.subtract(const Duration(minutes: 4)),
    ),
  ];
}
