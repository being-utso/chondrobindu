import 'package:chondrobindu/core/theme/app_theme.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:chondrobindu/screens/help_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestProfileNotifier extends UserProfileNotifier {
  _TestProfileNotifier(UserProfile initial) {
    state = initial;
  }
}

void main() {
  const profile = UserProfile(
    uid: 'u1',
    displayName: 'Utso Sayem',
    fullName: 'Shahriyer Sayem',
    email: 'utso@example.com',
    isLoaded: true,
  );

  testWidgets('HelpScreen renders cleanly in Dark & Light across Desktop (1440x900) and Mobile (390x844) without bKash', (tester) async {
    for (final size in [const Size(1440, 900), const Size(390, 844)]) {
      for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userProfileProvider.overrideWith((_) => _TestProfileNotifier(profile)),
            ],
            child: MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: MediaQueryData(size: size),
                child: const HelpScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Help Center & Support'), findsOneWidget);
        expect(find.text('BUILD v1.0.0'), findsOneWidget);
        expect(find.text('Website'), findsOneWidget);
        expect(find.text('Contact'), findsOneWidget);
        expect(find.text('Support via bKash'), findsNothing);
        expect(find.textContaining('bKash'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
