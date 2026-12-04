import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_notifier.dart';
import '../../features/chats/presentation/providers/chat_list_notifier.dart';

/// Root lifecycle observer that keeps `profiles.is_online` and `last_seen` synced.
class AppLifecyclePresenceObserver extends ConsumerStatefulWidget {
  const AppLifecyclePresenceObserver({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<AppLifecyclePresenceObserver> createState() =>
      _AppLifecyclePresenceObserverState();
}

class _AppLifecyclePresenceObserverState
    extends ConsumerState<AppLifecyclePresenceObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final notifier = ref.read(authNotifierProvider.notifier);
    switch (state) {
      case AppLifecycleState.resumed:
        notifier.updatePresence(isOnline: true);
        ref.read(chatListNotifierProvider.notifier).retryOutbox();
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        notifier.updatePresence(isOnline: false);
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
