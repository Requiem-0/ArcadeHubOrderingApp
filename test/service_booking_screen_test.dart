import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/features/services/service_booking_screen.dart';

void main() {
  Future<void> pumpBooking(WidgetTester tester, String location,
      {double width = 360}) async {
    // Tall, so the whole page is built and not just what fits on screen.
    tester.view.physicalSize = Size(width, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/service-booking',
          builder: (_, _) => const ServiceBookingScreen(),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    ));
    // The repository fakes a short delay before the service arrives, and the
    // wheel settles on a time one frame after it is first laid out.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('names the service being booked', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=srv-ps5');

    expect(find.text('PS5 Console Rental'), findsOneWidget);
    expect(find.text('Request booking'), findsOneWidget);
    // The page opens on a day with times left and the first free time, so
    // the footer already reads as a booking.
    expect(find.text('2 people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking a date updates the footer', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=srv-ps5');

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final strip = find.byKey(const Key('booking-date-strip'));
    await tester.tap(find.descendant(
      of: strip,
      matching: find.text('${tomorrow.day}'),
    ).first);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text(DateFormat('EEE, d MMM').format(tomorrow)),
      findsOneWidget,
    );
    expect(find.text('2 people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dates start today, with nothing behind it', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=srv-ps5');

    final strip = find.byKey(const Key('booking-date-strip'));
    expect(find.descendant(of: strip, matching: find.text('TODAY')),
        findsOneWidget);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final label = DateFormat('EEEE d MMMM').format(yesterday);
    expect(find.bySemanticsLabel(label), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says so when the link points at nothing', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=does-not-exist');

    expect(find.text('No longer available'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a narrow phone', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=srv-party',
        width: 300);

    expect(find.text('Private Room Booking'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('offers hour and minute as chips', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=srv-ps5');

    expect(find.byKey(const Key('booking-hour-picker')), findsOneWidget);
    expect(find.byKey(const Key('booking-minute-picker')), findsOneWidget);
    // Hours read as "3 PM" and stop at closing time; nothing outside the
    // opening hours is offered.
    expect(find.text('9 AM'), findsNothing);
    expect(find.text('11 PM'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens on a day that still has times', (tester) async {
    await pumpBooking(tester, '/service-booking?serviceId=srv-ps5');

    // Never on an empty day: the picker is showing times, not a "too late"
    // message, and the footer already has a date in it.
    expect(find.textContaining('Too late'), findsNothing);
    expect(find.byKey(const Key('booking-minute-picker')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the slots on offer', () {
    final today = DateTime(2026, 10, 5);
    final tomorrow = DateTime(2026, 10, 6);

    test('run from open to close in five-minute steps', () {
      final slots = openingSlots();
      expect(slots.first, const TimeOfDay(hour: 10, minute: 0));
      expect(slots[1], const TimeOfDay(hour: 10, minute: 5));
      expect(slots.last, const TimeOfDay(hour: 22, minute: 0));
      // Twelve hours of five-minute steps, plus the closing time itself.
      expect(slots, hasLength(145));
      expect(slots.every((s) => s.minute % 5 == 0), isTrue);
    });

    test('any time inside the hours counts, not just the offered ones', () {
      expect(timeIsWithinHours(const TimeOfDay(hour: 14, minute: 17)), isTrue);
      expect(timeIsWithinHours(const TimeOfDay(hour: 22, minute: 0)), isTrue);
      expect(timeIsWithinHours(const TimeOfDay(hour: 22, minute: 1)), isFalse);
      expect(timeIsWithinHours(const TimeOfDay(hour: 9, minute: 59)), isFalse);
    });

    test('a time already gone today is not bookable, to the minute', () {
      final now = DateTime(2026, 10, 5, 15, 30);

      expect(slotIsBookable(const TimeOfDay(hour: 14, minute: 0), today,
          now: now), isFalse);
      // Half past has just been reached, so it has gone.
      expect(slotIsBookable(const TimeOfDay(hour: 15, minute: 30), today,
          now: now), isFalse);
      expect(slotIsBookable(const TimeOfDay(hour: 15, minute: 31), today,
          now: now), isTrue);
      expect(slotIsBookable(const TimeOfDay(hour: 16, minute: 0), today,
          now: now), isTrue);
    });

    test('a later day offers the whole day', () {
      final now = DateTime(2026, 10, 5, 21, 0);

      expect(slotIsBookable(const TimeOfDay(hour: 10, minute: 0), tomorrow,
          now: now), isTrue);
    });

    test('outside opening hours is never bookable', () {
      final now = DateTime(2026, 10, 5, 9, 0);

      expect(slotIsBookable(const TimeOfDay(hour: 9, minute: 0), today,
          now: now), isFalse);
      expect(slotIsBookable(const TimeOfDay(hour: 23, minute: 0), tomorrow,
          now: now), isFalse);
      expect(slotIsBookable(const TimeOfDay(hour: 2, minute: 0), tomorrow,
          now: now), isFalse);
    });

    test('nothing is left once the venue has closed', () {
      final now = DateTime(2026, 10, 5, 22, 1);
      final left = [
        for (final s in openingSlots())
          if (slotIsBookable(s, today, now: now)) s,
      ];
      expect(left, isEmpty);
    });
  });
}
