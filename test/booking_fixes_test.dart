import 'package:arcadehuborderingapp/core/models/booking_request.dart';
import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  BookingRequest fromServer(String status, {String note = 'No Note'}) =>
      BookingRequest.fromApiJson({
        '_id': 'a',
        'name': 'PS5',
        'date': '2027-01-10T00:00:00.000Z',
        'time': '15:35',
        'status': status,
        'note': note,
      });

  test('a completed booking is not shown as pending or left editable', () {
    final booking = fromServer('completed');
    expect(booking.status, BookingStatus.completed);
    expect(booking.isOpen, isFalse);
  });

  test('the server placeholder is not treated as a note', () {
    expect(fromServer('pending').note, isNull);
    expect(fromServer('pending', note: 'Birthday').note, 'Birthday');
  });

  test('only an open booking at the same day and time counts as a repeat', () {
    final day = DateTime(2027, 1, 10);
    expect(fromServer('pending').isOpenAt(day, '15:35'), isTrue);
    expect(fromServer('pending').isOpenAt(day, '15:40'), isFalse);
    expect(fromServer('canceled').isOpenAt(day, '15:35'), isFalse);
  });

  test('a reschedule reason is added without losing the booking details', () {
    const note = '2 people · Package: 1 Hour';
    final first = BookingRequest.noteWithRescheduleReason(note, 'late');
    expect(first, '$note · Rescheduled: late');
    expect(
      BookingRequest.noteWithRescheduleReason(first, 'traffic'),
      '$note · Rescheduled: traffic',
    );
    expect(BookingRequest.noteWithRescheduleReason(note, '  '), isNull);
  });

  test('saved bookings are dropped when the session ends', () async {
    SharedPreferences.setMockInitialValues({
      ApiClient.bookingsCacheKey: <String>['x'],
    });
    await ApiClient().clearToken();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(ApiClient.bookingsCacheKey), isNull);
  });
}
