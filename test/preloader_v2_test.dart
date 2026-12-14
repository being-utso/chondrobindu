import 'package:chondrobindu/core/theme/app_theme.dart';
import 'package:chondrobindu/widgets/app_loading_screen.dart';
import 'package:chondrobindu/widgets/app_preloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AppLoadingScreen renders infinity-loop AppPreloader cleanly in Dark & Light across Desktop & Mobile', (tester) async {
    for (final size in [const Size(1440, 900), const Size(390, 844)]) {
      for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: MediaQueryData(size: size),
              child: const AppLoadingScreen(
                message: 'Loading academic profile...',
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(AppPreloader), findsOneWidget);
        expect(find.text('Loading academic profile...'), findsOneWidget);

        final preloaderBox = tester.getRect(find.byType(AppPreloader));
        await tester.pump(const Duration(milliseconds: 900));
        expect(tester.getRect(find.byType(AppPreloader)), preloaderBox);
        await tester.pump(const Duration(milliseconds: 900));
        expect(tester.getRect(find.byType(AppPreloader)), preloaderBox);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
