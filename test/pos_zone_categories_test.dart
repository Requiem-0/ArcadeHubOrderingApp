import 'dart:convert';

import 'package:arcadehuborderingapp/core/constants.dart';
import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:arcadehuborderingapp/core/repositories/pos_repository.dart';
import 'package:arcadehuborderingapp/core/repositories/service_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const id = '0123456789abcdef01234567';

  ServiceRepository repoFor(Map<String, dynamic> product) {
    final client = MockClient((request) async {
      final path = request.url.path;
      final Object body = path.endsWith('/categories')
          ? {
              'categories': [
                {'_id': 'c1', 'name': 'Bookings'},
                {'_id': 'c2', 'name': 'Area 51'},
                {'_id': 'c3', 'name': 'Rooftop'},
              ],
            }
          : path.endsWith('/$id')
              ? {'product': product}
              : {
                  'products': [product],
                };
      return http.Response(jsonEncode(body), 200);
    });
    return ServiceRepository(PosRepository(ApiClient(client: client)), false);
  }

  Map<String, dynamic> product(Object categories, {List<String> tags = const []}) =>
      {
        '_id': id,
        'name': 'Party Lounge PS5',
        'price': 500,
        'categories': categories,
        'tags': tags,
      };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConstants.groupBookingsByZone = true;
  });
  tearDown(() => AppConstants.groupBookingsByZone = false);

  test('a zone category beats the wording, in any position', () async {
    final repo = repoFor(product(['c1', 'c2']));
    expect(await repo.getServicesForExperience('area51'), hasLength(1));
    expect(await repo.getServicesForExperience('partyroom'), isEmpty);
    expect((await repo.getServiceById(id))?.experienceId, 'area51');
  });

  test('the zone can be a tag when there is only one category', () async {
    final repo = repoFor(product('c1', tags: ['rooftop']));
    expect((await repo.getServiceById(id))?.experienceId, 'rooftop');
  });

  test('a zone category alone does not make a product bookable', () async {
    final repo = repoFor(product('c3'));
    expect(await repo.getServiceById(id), isNull);
  });

  test('without a zone set, it is still guessed', () async {
    final repo = repoFor(product('c1'));
    expect((await repo.getServiceById(id))?.experienceId, 'partyroom');
  });
}
