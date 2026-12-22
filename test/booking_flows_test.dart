import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/core/models/booking_availability.dart';
import 'package:arcadehuborderingapp/core/models/booking_request.dart';
import 'package:arcadehuborderingapp/core/repositories/auth_repository.dart';
import 'package:arcadehuborderingapp/core/repositories/booking_repository.dart';
import 'package:arcadehuborderingapp/features/services/my_bookings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBookings implements BookingRepository {
  _FakeBookings(this.items);
  final List<BookingRequest> items;
  ({DateTime day, String time, String? note})? moved;

  @override
  Future<List<BookingRequest>> mine() async => items;

  @override
  Future<void> reschedule({
    required String id,
    required DateTime day,
    required String time,
    String? note,
  }) async => moved = (day: day, time: time, note: note);

  @override
  Future<BookingRequest> submit(BookingRequest request) async => request;

  @override
  Future<void> cancel(String id) async {}

  @override
  Future<Set<DateTime>> unavailable({required String zoneId}) async => const {};

  @override
  Future<BookingAvailability?> availability({
    required DateTime day,
    String? productId,
  }) async => null;
}

void main() {
  BookingRequest booking(BookingStatus status) => BookingRequest.create(
        serviceId: 's',
        serviceName: 'PS5',
        zoneId: 'playroom',
        zoneName: 'Playroom',
        day: DateTime.now().add(const Duration(days: 3)),
        time: '15:35',
        people: 2,
        note: '2 people',
      ).copyWith(status: status);

  Future<void> pump(WidgetTester tester, _FakeBookings repo) async {
    tester.view.physicalSize = const Size(480, 780); // test fonts run wide
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        bookingRepositoryProvider.overrideWithValue(repo),
        isLoggedInStateProvider.overrideWith((ref) async => true),
      ],
      child: MaterialApp(theme: AppTheme.dark, home: const MyBookingsScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a completed booking offers no changes', (tester) async {
    await pump(tester, _FakeBookings([booking(BookingStatus.completed)]));

    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Reschedule'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('rescheduling keeps the time and adds the reason', (tester) async {
    final repo = _FakeBookings([booking(BookingStatus.requested)]);
    await pump(tester, repo);

    await tester.tap(find.text('Reschedule'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('booking-hour-picker')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'late');
    await tester.ensureVisible(find.text('Confirm Reschedule'));
    await tester.tap(find.text('Confirm Reschedule'));
    await tester.pumpAndSettle();

    expect(repo.moved?.time, '15:35');
    expect(repo.moved?.note, '2 people · Rescheduled: late');
    expect(tester.takeException(), isNull);
    // Let the success toast finish.
    await tester.pump(const Duration(seconds: 5));
  });
}
