import 'dart:convert';

import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:arcadehuborderingapp/core/repositories/pos_repository.dart';
import 'package:arcadehuborderingapp/core/repositories/service_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Map<String, dynamic> product(String id, String name, String category) => {
        '_id': id,
        'name': name,
        'price': 500,
        'categories': [category],
        'isAvailable': true,
        'showInOrdering': true,
      };

  PosRepository pos() => PosRepository(ApiClient(
        client: MockClient((request) async {
          final body = request.url.path.endsWith('/categories')
              ? {
                  'categories': [
                    {'_id': 'c1', 'name': 'Drinks'},
                    {'_id': 'c2', 'name': 'Book-Partyroom'},
                  ],
                }
              : {
                  'products': [
                    product('0123456789abcdef01234567', 'Latte', 'c1'),
                    product('0123456789abcdef01234568', 'Karaoke', 'c2'),
                  ],
                };
          return http.Response(jsonEncode(body), 200);
        }),
      ));

  test('a Book- item is not on any menu, but can still be booked', () async {
    final container = ProviderContainer(
      overrides: [posRepositoryProvider.overrideWithValue(pos())],
    );
    addTearDown(container.dispose);

    final menu = await container.read(catalogProvider.future);
    expect(menu.map((p) => p.name), ['Latte']);

    final bookable = await ServiceRepository(pos(), false).getAllServices();
    expect(bookable.map((s) => s.name), ['Karaoke']);
    expect(bookable.single.experienceId, 'partyroom');
  });

  test('a zone page menu leaves out bookable items too', () async {
    final container = ProviderContainer(
      overrides: [posRepositoryProvider.overrideWithValue(pos())],
    );
    addTearDown(container.dispose);

    // The Playroom page used to list the whole catalogue, Karaoke included.
    for (final zone in ['playroom', 'partyroom', 'sportsbar', 'rooftop']) {
      final menu = await container.read(zoneProductsProvider(zone).future);
      expect(menu.map((p) => p.name), isNot(contains('Karaoke')),
          reason: zone);
    }
    final playroom = await container.read(zoneProductsProvider('playroom').future);
    expect(playroom.map((p) => p.name), contains('Latte'));
  });
}
