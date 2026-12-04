import 'package:flutter/material.dart';

import 'chat_list_screen.dart';

/// Chats tab entry screen delegating to [ChatListScreen].
class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ChatListScreen();
  }
}
