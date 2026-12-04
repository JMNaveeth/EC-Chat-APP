import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ec_chat/features/auth/data/auth_repository.dart';
import 'package:ec_chat/features/auth/domain/models/user_profile.dart';
import 'package:ec_chat/features/auth/presentation/providers/auth_notifier.dart';
import 'package:ec_chat/main.dart';

class _FailingUpdateAuthRepository extends AuthRepository {
  @override
  Stream<AuthState>? get onAuthStateChange => null;

  @override
  Session? get currentSession => null;

  @override
  Future<UserProfile> updateProfile({
    required String userId,
    String? name,
    String? preferredLanguage,
    String? profileImageUrl,
  }) async {
    throw const AuthFailure('Simulated profile update error');
  }
}

void main() {
  testWidgets(
    'Splash -> Login -> Register -> Preview Home -> Profile navigation flow',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: EcChatApp()));

      expect(find.text('EC Communication V2'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('Continue to Home (Preview)'), findsOneWidget);

      // Navigate to RegisterScreen and back.
      final createAccount = find.text('Create account');
      await tester.ensureVisible(createAccount);
      await tester.tap(createAccount);
      await tester.pumpAndSettle();
      expect(find.text('Join EC Communication'), findsOneWidget);
      expect(find.text('Preferred Language'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Enter Preview Home shell.
      final previewButton = find.text('Continue to Home (Preview)');
      await tester.ensureVisible(previewButton);
      await tester.tap(previewButton);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('Calls'), findsOneWidget);
      expect(find.text('Translate'), findsOneWidget);

      // Open ProfileScreen via avatar icon.
      await tester.tap(find.byTooltip('Profile & Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Profile & Settings'), findsOneWidget);
      expect(find.text('EC-PREVIEW1'), findsOneWidget);
    },
  );

  test(
    'AuthNotifier preserves authenticated state when profile update fails',
    () async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _FailingUpdateAuthRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authNotifierProvider.notifier);
      notifier.signInPreview();

      // Simulate live (non-preview) authenticated profile state to hit repo.
      notifier.state = const AuthSessionState(
        status: AuthStatus.authenticated,
        isPreviewMode: false,
        profile: UserProfile(
          id: 'user-1',
          profileId: 'EC-1234ABCD',
          email: 'user@ecchat.app',
          name: 'Original Name',
          preferredLanguage: 'en',
        ),
      );

      await expectLater(
        () => notifier.updateProfile(name: 'Broken Update'),
        throwsA(isA<AuthFailure>()),
      );

      final afterFailure = container.read(authNotifierProvider);
      expect(afterFailure.status, AuthStatus.authenticated);
      expect(afterFailure.isBusy, isFalse);
      expect(afterFailure.profile?.name, 'Original Name');
    },
  );
}
