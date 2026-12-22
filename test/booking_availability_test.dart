import 'dart:convert';

import 'package:arcadehuborderingapp/core/models/booking_availability.dart';
import 'package:arcadehuborderingapp/core/models/booking_request.dart';
import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:arcadehuborderingapp/core/repositories/booking_repository.dart';
import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/features/services/widgets/slot_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _productId = '665f1c2a9b1e4a0012a3b4d1';

http.Response _json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Map<String, dynamic> _availability() => {
      'status': 'success',
      'data': {
        'date': '2026-12-24',
        'businessId': 'b',
        'productId': null,
        'capacity': 1,
        'durationMinutes': 60,
        'openingHours': {'open': '10:00', 'close': '22:00'},
        'taken': ['10:05'],
        'slots': [
          {'time': '10:00', 'available': true, 'remaining': 1},
          {'time': '10:05', 'available': false, 'remaining': 0},
          {'time': '10:10', 'available': true, 'remaining': 2},
        ],
      },
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'auth_token': 'token'}));

  BookingRequest request({String? productId}) => BookingRequest.create(
        serviceId: 'srv',
        serviceName: 'PS5 (1 Hour)',
        zoneId: '',
        zoneName: '',
        day: DateTime(2026, 12, 24),
        time: '15:35',
        people: 3,
        note: 'Birthday',
        productId: productId,
        variantId: productId == null ? null : 'var1',
        addonIds: productId == null ? const [] : const ['add1'],
      );

  group('availability', () {
    test('reads which start times are free', () {
      final a = BookingAvailability.fromJson(
        Map<String, dynamic>.from(_availability()['data'] as Map),
      );
      expect(a.isFree('10:00'), isTrue);
      expect(a.isFree('10:05'), isFalse);
      expect(a.isFree('10:10'), isTrue);
      // Not listed at all means not offered.
      expect(a.isFree('03:00'), isFalse);
      expect(a.isFull, isFalse);
      expect(a.durationMinutes, 60);
    });

    test('a day with nothing free is full', () {
      final a = BookingAvailability.fromJson({
        'slots': [
          {'time': '10:00', 'available': false, 'remaining': 0},
        ],
      });
      expect(a.isFull, isTrue);
    });

    test('asks the server for the day and product', () async {
      Uri? seen;
      final repo = ApiBookingRepository(ApiClient(
        client: MockClient((r) async {
          seen = r.url;
          return _json(200, _availability());
        }),
      ));

      final a = await repo.availability(
        day: DateTime(2026, 12, 24),
        productId: _productId,
      );

      expect(seen!.path, endsWith('/booking/availability'));
      expect(seen!.queryParameters['date'], '2026-12-24');
      expect(seen!.queryParameters['productId'], _productId);
      expect(seen!.queryParameters['businessId'], isNotEmpty);
      expect(a!.isFree('10:00'), isTrue);
    });

    test('falls back to the whole venue when the product is not bookable',
        () async {
      final asked = <Map<String, String>>[];
      final repo = ApiBookingRepository(ApiClient(
        client: MockClient((r) async {
          asked.add(r.url.queryParameters);
          if (r.url.queryParameters.containsKey('productId')) {
            return _json(400, {
              'status': 'fail',
              'message': 'not bookable',
              'code': 'NOT_BOOKABLE',
            });
          }
          return _json(200, _availability());
        }),
      ));

      final a = await repo.availability(
        day: DateTime(2026, 12, 24),
        productId: _productId,
      );

      expect(asked.length, 2);
      expect(a!.isFree('10:00'), isTrue);
    });

    test('remembers the last good answer through a short outage', () async {
      ApiBookingRepository.forgetAvailability();
      var up = true;
      var clock = DateTime(2026, 12, 23, 12);
      final repo = ApiBookingRepository(
        ApiClient(
          client: MockClient((_) async => up
              ? _json(200, _availability())
              : _json(500, {'message': 'down'})),
        ),
        now: () => clock,
      );
      final day = DateTime(2026, 12, 24);

      expect((await repo.availability(day: day))!.isFree('10:00'), isTrue);

      up = false;
      clock = clock.add(const Duration(minutes: 5));
      final during = await repo.availability(day: day);
      expect(during, isNotNull);
      expect(during!.isFree('10:05'), isFalse);

      // Too old to trust: back to offering every time.
      clock = clock.add(const Duration(minutes: 30));
      expect(await repo.availability(day: day), isNull);
    });

    test('is null, not an error, when the server cannot answer', () async {
      ApiBookingRepository.forgetAvailability();
      final repo = ApiBookingRepository(ApiClient(
        client: MockClient((_) async => _json(500, {'message': 'down'})),
      ));
      expect(await repo.availability(day: DateTime(2026, 12, 24)), isNull);
    });
  });

  group('booking', () {
    test('sends the product, variant, extras and headcount', () async {
      Map<String, dynamic>? sent;
      final repo = ApiBookingRepository(ApiClient(
        client: MockClient((r) async {
          sent = jsonDecode(r.body) as Map<String, dynamic>;
          return _json(201, {
            'status': 'success',
            'data': {
              'appointment': {
                '_id': 'a1',
                'name': 'PS5 (1 Hour)',
                'date': '2026-12-24',
                'time': '15:35',
                'status': 'pending',
                'people': 3,
                'price': 1700,
                'productId': _productId,
              },
            },
          });
        }),
      ));

      final created = await repo.submit(request(productId: _productId));

      expect(sent!['productId'], _productId);
      expect(sent!['variantId'], 'var1');
      expect(sent!['addonIds'], ['add1']);
      expect(sent!['people'], 3);
      expect(sent!.containsKey('price'), isFalse);
      // The headcount is a field now, not text in the note.
      expect(sent!['note'], 'Birthday');
      // The price shown is the one the server worked out.
      expect(created.price, 1700);
      expect(created.productId, _productId);
    });

    test('books as an ordinary venue booking when the product is not bookable',
        () async {
      final bodies = <Map<String, dynamic>>[];
      final repo = ApiBookingRepository(ApiClient(
        client: MockClient((r) async {
          final body = jsonDecode(r.body) as Map<String, dynamic>;
          bodies.add(body);
          if (body.containsKey('productId')) {
            return _json(400, {
              'status': 'fail',
              'message': 'not bookable',
              'code': 'NOT_BOOKABLE',
            });
          }
          return _json(201, {
            'status': 'success',
            'data': {
              'appointment': {
                '_id': 'a2',
                'name': 'PS5 (1 Hour)',
                'date': '2026-12-24',
                'time': '15:35',
                'status': 'pending',
              },
            },
          });
        }),
      ));

      await repo.submit(request(productId: _productId));

      expect(bodies.length, 2);
      expect(bodies.last.containsKey('productId'), isFalse);
      // Without a product the headcount has to travel in the note.
      expect(bodies.last['note'], contains('3 people'));
    });

    test('says plainly when someone else took the time', () async {
      final repo = ApiBookingRepository(ApiClient(
        client: MockClient((_) async => _json(409, {
              'status': 'fail',
              'message': 'Slot unavailable',
              'code': 'SLOT_TAKEN',
            })),
      ));

      expect(
        () => repo.submit(request(productId: _productId)),
        throwsA(isA<BookingDeliveryException>()
            .having((e) => e.slotTaken, 'slotTaken', isTrue)
            .having((e) => e.message, 'message', contains('pick another'))),
      );
    });
  });

  group('the time picker', () {
    Future<TimeOfDay?> pumpWheel(
      WidgetTester tester,
      BookingAvailability? availability,
    ) async {
      TimeOfDay? picked;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(child: BookingTimePicker(
            day: DateTime.now().add(const Duration(days: 3)),
            selected: null,
            accent: Colors.red,
            availability: availability,
            onPick: (t) => picked = t,
          )),
        ),
      ));
      await tester.pump();
      await tester.pump();
      return picked;
    }

    testWidgets('starts on the first free time, not a taken one',
        (tester) async {
      final a = BookingAvailability.fromJson({
        'slots': [
          {'time': '15:00', 'available': false, 'remaining': 0},
          {'time': '15:05', 'available': true, 'remaining': 1},
        ],
      });
      expect(await pumpWheel(tester, a), const TimeOfDay(hour: 15, minute: 5));
    });

    testWidgets('shows a taken time greyed out instead of dropping it',
        (tester) async {
      final a = BookingAvailability.fromJson({
        'slots': [
          {'time': '15:00', 'available': false, 'remaining': 0},
          {'time': '15:05', 'available': true, 'remaining': 1},
        ],
      });
      final semantics = tester.ensureSemantics();
      await pumpWheel(tester, a);

      expect(find.byKey(const Key('slot-15:00')), findsOneWidget);
      expect(find.byKey(const Key('slot-15:05')), findsOneWidget);
      expect(find.bySemanticsLabel('3:00, already booked'), findsOneWidget);
      expect(find.textContaining('Grey times are already booked'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a taken time cannot be picked', (tester) async {
      final a = BookingAvailability.fromJson({
        'slots': [
          {'time': '15:00', 'available': false, 'remaining': 0},
          {'time': '15:05', 'available': true, 'remaining': 1},
        ],
      });
      TimeOfDay? picked;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(child: BookingTimePicker(
            day: DateTime.now().add(const Duration(days: 3)),
            selected: const TimeOfDay(hour: 15, minute: 5),
            accent: Colors.red,
            availability: a,
            onPick: (t) => picked = t,
          )),
        ),
      ));
      await tester.pump();
      await tester.pump();
      picked = null;

      await tester.tap(find.byKey(const Key('slot-15:00')));
      await tester.pump();
      expect(picked, isNull);
    });

    testWidgets('leaves out times the venue does not offer at all',
        (tester) async {
      // 21:05 is on the list; 22:00 is not (too late to finish before close).
      final a = BookingAvailability.fromJson({
        'slots': [
          {'time': '21:05', 'available': true, 'remaining': 1},
        ],
      });
      await pumpWheel(tester, a);

      expect(find.byKey(const Key('slot-21:05')), findsOneWidget);
      expect(find.byKey(const Key('slot-22:00')), findsNothing);
      expect(find.byKey(const Key('hour-22')), findsNothing);
    });

    testWidgets('offers every time when availability is not known',
        (tester) async {
      expect(await pumpWheel(tester, null), const TimeOfDay(hour: 10, minute: 0));
    });

    testWidgets('says so when the day is full', (tester) async {
      final a = BookingAvailability.fromJson({
        'slots': [
          {'time': '15:00', 'available': false, 'remaining': 0},
        ],
      });
      await pumpWheel(tester, a);
      expect(find.textContaining('Fully booked'), findsOneWidget);
    });
  });
}
