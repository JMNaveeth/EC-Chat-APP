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
