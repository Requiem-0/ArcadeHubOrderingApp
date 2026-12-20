import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/shared/widgets/bottom_nav_bar.dart';

void main() {
  // The client asked for every tab to be named, selected or not, so all five
  // names have to be on the bar at every width, whichever tab is active, and
  // the row still has to fit.
  const labels = ['Home', 'Menu', 'Book', 'Cart', 'Profile'];

  for (final width in [290.0, 320.0, 360.0]) {
    for (var tab = 0; tab < 5; tab++) {
      testWidgets('fits at ${width.toInt()}px with tab $tab active',
          (tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              bottomNavigationBar:
                  AppBottomNavBar(currentIndex: tab, onTap: (_) {}),
            ),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 300));
        for (final label in labels) {
          expect(find.text(label), findsOneWidget, reason: '$label is named');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
