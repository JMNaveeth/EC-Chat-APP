import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_state_provider.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/calls/presentation/screens/calls_screen.dart';
import '../../features/chats/presentation/screens/chats_screen.dart';
import '../../features/friends/presentation/screens/friends_screen.dart';
import '../../features/translation/presentation/screens/translation_screen.dart';
import '../widgets/home_shell_screen.dart';

/// Named route paths for EC Communication V2.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String chats = '/chats';
  static const String friends = '/friends';
  static const String calls = '/calls';
  static const String translation = '/translation';
}

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Application-wide GoRouter with Riverpod-driven authentication redirect guard.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthStatus>(authStateProvider, (_, _) {
    refreshNotifier.refresh();
  });
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authStatus = ref.read(authStateProvider);
      final location = state.matchedLocation;

      switch (authStatus) {
        case AuthStatus.initializing:
          return location == AppRoutes.splash ? null : AppRoutes.splash;
        case AuthStatus.unauthenticated:
          return location == AppRoutes.login ? null : AppRoutes.login;
        case AuthStatus.authenticated:
          if (location == AppRoutes.splash || location == AppRoutes.login) {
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
