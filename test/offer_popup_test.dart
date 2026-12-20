import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/core/models/promotion.dart';
import 'package:arcadehuborderingapp/core/repositories/promotion_repository.dart';
import 'package:arcadehuborderingapp/features/home/widgets/offer_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const offer = LiveOffer(
    id: 'o1',
    name: 'Easter',
    description: '',
    type: 'percent',
    value: 10,
    image: 'https://example.com/easter.jpg',
  );

  Future<void> openApp(WidgetTester tester, {double height = 780}) async {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        liveOffersProvider.overrideWith((_) async => const [offer]),
        promoBannersProvider.overrideWith((_) async => const []),
      ],
      child: MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.dark,
        home: const Scaffold(body: OfferPopupGate()),
      ),
    ));
    // Not pumpAndSettle: the image placeholder pulses for as long as it loads.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> press(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the cross closes it until the next launch', (tester) async {
    await openApp(tester);
    expect(find.text('Easter · 10% OFF'), findsOneWidget);

    await press(tester, find.byTooltip('Close'));
    expect(find.byType(Dialog), findsNothing);

    await openApp(tester);
    expect(find.byType(Dialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("ticking don't show again is remembered", (tester) async {
    await openApp(tester);
    await press(tester, find.text("Don't show again"));
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await press(tester, find.byTooltip('Close'));

    await openApp(tester);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('fits a short screen', (tester) async {
    await openApp(tester, height: 560);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
