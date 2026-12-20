import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/core/models/promotion.dart';
import 'package:arcadehuborderingapp/core/repositories/promotion_repository.dart';
import 'package:arcadehuborderingapp/features/home/widgets/offer_items.dart';
import 'package:arcadehuborderingapp/features/home/widgets/offer_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LiveOffer offer(String id) => LiveOffer(
        id: id,
        name: 'Offer $id',
        description: '',
        type: 'percent',
        value: 10,
        image: 'https://example.com/$id.jpg',
        minSpend: 500,
      );

  Future<void> pump(
    WidgetTester tester,
    List<double> aspects, {
    Size size = const Size(392, 870),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        liveOffersProvider.overrideWith(
          (_) async => [for (var i = 0; i < aspects.length; i++) offer('$i')],
        ),
        promoBannersProvider.overrideWith((_) async => const []),
        offerAspectProvider.overrideWith(
          (ref, url) async => aspects[
              int.parse(url.split('/').last.split('.').first)],
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: SingleChildScrollView(child: OfferSlider()),
        ),
      ),
    ));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // Tall poster, square, wide banner, very tall.
  for (final aspect in [3 / 4, 1.0, 16 / 9, 9 / 21]) {
    for (final width in [320.0, 392.0, 800.0]) {
      testWidgets('a ${aspect.toStringAsFixed(2)} picture at ${width.toInt()}px',
          (tester) async {
        await pump(tester, [aspect], size: Size(width, 900));

        final art = tester.getSize(find.byType(OfferArtwork));
        expect(art.width, lessThanOrEqualTo(width));
        expect(art.height, lessThanOrEqualTo(300.01));
        // Cut to the picture, unless that would leave no room for the text.
        if (300 * aspect >= 160) {
          expect(art.width / art.height, closeTo(aspect, 0.001));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the section is the same height whatever the shapes',
      (tester) async {
    final heights = <double>[];
    for (final aspect in [3 / 4, 16 / 9]) {
      await pump(tester, [aspect]);
      heights.add(tester.getSize(find.byType(OfferSlider)).height);
    }
    expect(heights.toSet(), hasLength(1));
  });

  testWidgets('mixed shapes sit in one row, each its own width',
      (tester) async {
    await pump(tester, [3 / 4, 16 / 9]);

    expect(
      tester.getSize(find.byType(OfferArtwork).first).width,
      closeTo(225, 0.01),
    );
    // The row moves on by itself.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
