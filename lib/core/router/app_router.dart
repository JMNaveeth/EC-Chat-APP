import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_notifier.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/profile_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/calls/domain/models/call_models.dart';
import '../../features/calls/presentation/screens/call_screen.dart';
import '../../features/calls/presentation/screens/calls_screen.dart';
import '../../features/chats/domain/models/chat_conversation.dart';
import '../../features/chats/presentation/screens/chat_room_screen.dart';
import '../../features/chats/presentation/screens/chats_screen.dart';
import '../../features/friends/presentation/screens/friends_screen.dart';
import '../../features/friends/presentation/screens/requests_screen.dart';
import '../../features/groups/domain/models/group_models.dart';
import '../../features/groups/presentation/screens/group_chat_room_screen.dart';
import '../../features/translation/presentation/screens/translation_screen.dart';
import '../widgets/home_shell_screen.dart';

/// Named route paths for EC Communication V2.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String profile = '/profile';
  static const String chats = '/chats';
  static const String chatRoom = '/chats/room/:peerId';
  static String chatRoomPath(String peerId) => '/chats/room/$peerId';
  static const String groupRoom = '/chats/group/:groupId';
  static String groupRoomPath(String groupId) => '/chats/group/$groupId';
  static const String friends = '/friends';
  static const String friendRequests = '/friends/requests';
  static const String calls = '/calls';
  static const String call = '/call';
  static const String translation = '/translation';
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Application-wide GoRouter with Riverpod-driven authentication redirect guard.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthStatus>(authStatusProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authStatus = ref.read(authStatusProvider);
      final location = state.matchedLocation;

      switch (authStatus) {
        case AuthStatus.initializing:
          return location == AppRoutes.splash ? null : AppRoutes.splash;
        case AuthStatus.unauthenticated:
          if (location == AppRoutes.login || location == AppRoutes.register) {
            return null;
          }
          return AppRoutes.login;
        case AuthStatus.authenticated:
          if (location == AppRoutes.splash ||
              location == AppRoutes.login ||
              location == AppRoutes.register) {
            return AppRoutes.chats;
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.friendRequests,
        builder: (context, state) => const RequestsScreen(),
      ),
      GoRoute(
        path: AppRoutes.chatRoom,
        builder: (context, state) {
          final peerId = state.pathParameters['peerId'] ?? '';
          final extra = state.extra;
          return ChatRoomScreen(
            peerId: peerId,
            initialConversation: extra is ChatConversation ? extra : null,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.groupRoom,
        builder: (context, state) {
          final groupId = state.pathParameters['groupId'] ?? '';
          final extra = state.extra;
          return GroupChatRoomScreen(
            groupId: groupId,
            initialGroup: extra is ChatGroup ? extra : null,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.call,
        builder: (context, state) {
          final args = state.extra as CallScreenArgs;
          return CallScreen(args: args);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return HomeShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.chats,
                builder: (context, state) => const ChatsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.friends,
                builder: (context, state) => const FriendsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.calls,
                builder: (context, state) => const CallsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.translation,
                builder: (context, state) => const TranslationScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
