import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ec_chat/main.dart';

void main() {
  testWidgets(
    'Splash bootstraps to LoginScreen and preview sign-in opens HomeShellScreen',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: EcChatApp()));

      // Initial route renders SplashScreen.
      expect(find.text('EC Communication V2'), findsOneWidget);

      // Post-frame microtask transitions unauthenticated app to LoginScreen.
      await tester.pumpAndSettle();
      expect(find.text('Continue to Home (Preview)'), findsOneWidget);

      // Tapping preview sign-in navigates through auth guard to HomeShellScreen.
      await tester.tap(find.text('Continue to Home (Preview)'));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('Calls'), findsOneWidget);
      expect(find.text('Translate'), findsOneWidget);
    },
  );
}
