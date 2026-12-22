import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/core/models/service.dart';
import 'package:arcadehuborderingapp/core/repositories/pos_repository.dart';
import 'package:arcadehuborderingapp/core/repositories/service_repository.dart';
import 'package:arcadehuborderingapp/features/experiences/experience_detail_screen.dart';
import 'package:arcadehuborderingapp/shared/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, List<ServiceModel> services) async {
    tester.view.physicalSize = const Size(400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        servicesProvider('partyroom').overrideWith((ref) async => services),
        zoneProductsProvider('partyroom').overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        home: const ExperienceDetailScreen(experienceId: 'partyroom'),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  testWidgets("a bookable service shows its own photo on its zone's page",
      (tester) async {
    await pump(tester, const [
      ServiceModel(
        id: 'k',
        experienceId: 'partyroom',
        name: 'Karaoke',
        description: 'Sing.',
        price: 1100,
        isBookable: true,
        imageUrl: 'https://example.com/karaoke.webp',
      ),
    ]);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pump();
    final photo = find.byWidgetPredicate((w) =>
        w is AppNetworkImage && w.url == 'https://example.com/karaoke.webp');
    expect(photo, findsOneWidget);
  });
}
