import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/features/home/venue_map/venue_floor_plan.dart';

void main() {
  const size = Size(360, 240);

  test('every room on the plan points at its own zone', () {
    for (final id in [
      'playroom',
      'partyroom',
      'rooftop',
      'sportsbar',
      'area51',
      'easyroom',
    ]) {
      expect(
        floorPlanZoneAt(floorPlanZoneCentre(id, size), size),
        id,
        reason: 'the middle of $id should open $id',
      );
    }
  });

  test('a tap off the rooms opens nothing', () {
    // The top-left corner of the drawing is outside the building: the plan is
    // an isometric diamond, so the corners are empty paper.
    expect(floorPlanZoneAt(const Offset(2, 2), size), isNull);
  });

  testWidgets('tapping a room on the plan opens that zone', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showVenueFloorPlan(context),
                child: const Text('plan'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/experience/:id',
          builder: (context, state) =>
              Scaffold(body: Text('zone ${state.pathParameters['id']}')),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    );
    await tester.tap(find.text('plan'));
    await tester.pumpAndSettle();

    final plan = find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.byType(CustomPaint),
    );
    final box = tester.getRect(plan.first);
    await tester.tapAt(
      box.topLeft + floorPlanZoneCentre('playroom', box.size),
    );
    await tester.pumpAndSettle();

    expect(find.text('zone playroom'), findsOneWidget);
  });
}
