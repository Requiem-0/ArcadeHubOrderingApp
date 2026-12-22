import 'dart:convert';

import 'package:arcadehuborderingapp/core/constants.dart';
import 'package:arcadehuborderingapp/core/models/table_session.dart';
import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:arcadehuborderingapp/core/repositories/order_repository.dart';
import 'package:arcadehuborderingapp/core/repositories/table_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _table = '665f1c2a9b1e4a0012a3b4c9';

http.Response _json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  final biz = AppConstants.activeBusinessId;

  group('reading a table QR', () {
    test('a link with the ids in its query', () {
      final qr = TableQr.parse(
        'https://order.example.com/qr?businessId=$biz&tableId=$_table&name=A1',
      )!;
      expect(qr.businessId, biz);
      expect(qr.tableId, _table);
      expect(qr.name, 'A1');
    });

    test('the printed POS codes: business id and table name only', () {
      final qr = TableQr.parse(
        'https://order.rebuzzpos.com/table?businessId=$biz&name=A1',
      )!;
      expect(qr.businessId, biz);
      expect(qr.name, 'A1');
      expect(qr.tableId, isNull);
      // A name alone says nothing about the venue, so it is not enough.
      expect(TableQr.parse('https://order.rebuzzpos.com/table?name=A1'), isNull);
    });

    test('short query names', () {
      final qr = TableQr.parse('https://x.io/?b=$biz&t=$_table')!;
      expect(qr.businessId, biz);
      expect(qr.tableId, _table);
    });

    test('ids as the last two path segments', () {
      final qr = TableQr.parse('https://x.io/menu/$biz/$_table')!;
      expect(qr.businessId, biz);
      expect(qr.tableId, _table);
    });

    test('JSON', () {
      final qr = TableQr.parse(
        jsonEncode({'businessId': biz, 'tableId': _table, 'name': 'Table 5'}),
      )!;
      expect(qr.tableId, _table);
      expect(qr.name, 'Table 5');
    });

    test('a pair, or just the table id', () {
      expect(TableQr.parse('$biz:$_table')!.businessId, biz);
      final only = TableQr.parse(_table)!;
      expect(only.businessId, isNull);
      expect(only.tableId, _table);
    });

    test('anything else is not a table', () {
      expect(TableQr.parse(''), isNull);
      expect(TableQr.parse('hello'), isNull);
      expect(TableQr.parse('https://example.com/menu'), isNull);
      expect(TableQr.parse('{"foo":1}'), isNull);
    });

    test('the label without the word Table', () {
      const s = TableSession(businessId: 'b', tableId: 't', name: 'Table A1');
      expect(s.shortName, 'A1');
      expect(
        const TableSession(businessId: 'b', tableId: 't', name: 'A1').shortName,
        'A1',
      );
    });
  });

  group('seating a customer', () {
    TableSessionController controllerFor(
      MockClientHandler handler, {
      ApiClient? client,
    }) {
      final c = client ?? ApiClient(client: MockClient(handler));
      return TableSessionController(c, OrderRepository(c));
    }

    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('a guest takes the table session and is remembered', () async {
      http.Request? seen;
      final c = ApiClient(client: MockClient((r) async {
        seen = r;
        return _json(200, {
          'status': 'success',
          'sessionToken': 'guest.token',
          'table': {'name': 'A1'},
        });
      }));
      final controller = TableSessionController(c, OrderRepository(c));

      final session =
          await controller.scan('https://x.io/?businessId=$biz&tableId=$_table');

      expect(seen!.url.path, endsWith('/auth/qr-login'));
      expect(jsonDecode(seen!.body)['tableId'], _table);
      expect(session.name, 'A1');
      expect(controller.state?.tableId, _table);
      expect(await c.getToken(), 'guest.token');
      expect(
        (await SharedPreferences.getInstance())
            .getString('arcade_hub_table_session'),
        isNotNull,
      );
    });

    test('the printed code logs in by name, with no table id', () async {
      Map<String, dynamic>? sent;
      final c = ApiClient(client: MockClient((r) async {
        sent = jsonDecode(r.body) as Map<String, dynamic>;
        return _json(200, {
          'status': 'success',
          'sessionToken': 'guest.token',
          'role': 'table_user',
          'customerName': 'A1',
          'expiresAt': DateTime.now()
              .add(const Duration(hours: 2))
              .toUtc()
              .toIso8601String(),
        });
      }));
      final controller = TableSessionController(c, OrderRepository(c));

      final session = await controller.scan(
        'https://order.rebuzzpos.com/table?businessId=$biz&name=A1',
      );

      expect(sent!.containsKey('tableId'), isFalse);
      expect(sent!['name'], 'A1');
      expect(session.name, 'A1');
      expect(session.ownsToken, isTrue);
      expect(session.isExpired(), isFalse);
    });

    test('an ended table session takes its guest login with it', () async {
      SharedPreferences.setMockInitialValues({
        'auth_token': 'guest.token',
        'arcade_hub_table_session': TableSession(
          businessId: biz,
          tableId: '',
          name: 'A1',
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ownsToken: true,
        ).encode(),
      });
      final c = ApiClient(client: MockClient((_) async => _json(200, {})));
      final controller = TableSessionController(c, OrderRepository(c));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(controller.state, isNull);
      expect(await c.getToken(), anyOf(isNull, isEmpty));
    });

    test('a signed-in customer keeps their own account', () async {
      SharedPreferences.setMockInitialValues({'auth_token': 'my.token'});
      final c = ApiClient(client: MockClient((_) async =>
          _json(200, {'sessionToken': 'guest.token', 'tableName': 'A2'})));
      final controller = TableSessionController(c, OrderRepository(c));

      final session = await controller.scan('$biz:$_table');

      expect(session.name, 'A2');
      expect(await c.getToken(), 'my.token');
    });

    test('says so when the table is not found', () async {
      final controller = controllerFor((_) async => _json(404, {
            'status': 'fail',
            'message': 'Invalid QR / Table not found',
          }));
      expect(
        () => controller.scan('$biz:$_table'),
        throwsA(isA<TableScanException>()
            .having((e) => e.message, 'message', contains('could not find'))),
      );
    });

    test('turns down a code that is not a table, without calling out', () async {
      var called = false;
      final controller = controllerFor((_) async {
        called = true;
        return _json(200, {});
      });
      await expectLater(
        controller.scan('https://example.com'),
        throwsA(isA<TableScanException>()),
      );
      expect(called, isFalse);
    });

    test('turns down another venue', () async {
      final controller = controllerFor((_) async => _json(200, {}));
      await expectLater(
        controller.scan('${'0' * 24}:$_table'),
        throwsA(isA<TableScanException>()
            .having((e) => e.message, 'message', contains('another venue'))),
      );
    });

    test('leaving forgets the table', () async {
      final controller = controllerFor((_) async => _json(200, {}));
      await controller.scan('$biz:$_table');
      await controller.leave();
      expect(controller.state, isNull);
      expect(
        (await SharedPreferences.getInstance())
            .getString('arcade_hub_table_session'),
        isNull,
      );
    });
  });
}
