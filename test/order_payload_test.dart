import 'dart:convert';

import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:arcadehuborderingapp/core/repositories/order_repository.dart';
import 'package:arcadehuborderingapp/features/cart/cart_provider.dart';
import 'package:arcadehuborderingapp/features/catalogue/data/product_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const product = ProductModel(
    id: 'p1',
    name: 'Fries',
    emoji: 'x',
    price: 100,
    category: 'Food',
    description: '',
    variants: [
      ProductVariant(id: 'vi1', label: 'Large', price: 300, groupId: 'vg1'),
    ],
    addons: [ProductAddon(id: 'a1', name: 'Cheese', price: 50)],
  );

  // What POST /api/ticket lists for a line. Anything else is a 400.
  const allowed = {
    'product',
    'productName',
    'quantity',
    'unitPrice',
    'note',
    'variant',
    'variantItems',
    'addons',
    'discounts',
  };

  test('an order line carries only the fields the ticket API accepts', () {
    final item = CartItem(
      id: 'l1',
      product: product,
      variant: product.variants.first,
      addons: const {'a1': 2},
      quantity: 3,
    ).toApiItem();

    expect(item.keys.toSet().difference(allowed), isEmpty);
    expect(item['product'], 'p1');
    expect(item['quantity'], 3);
    expect(item['variant'], 'vg1');
    expect((item['variantItems'] as Map)['_id'], 'vi1');
    // Add-ons are a list of {addonId, quantity}, not a map.
    expect(item['addons'], [
      {'addonId': 'a1', 'quantity': 2},
    ]);
  });

  test('a plain line has no variant or add-on fields', () {
    final item = CartItem(id: 'l2', product: product, quantity: 1).toApiItem();
    expect(item.keys.toSet().difference(allowed), isEmpty);
    expect(item.containsKey('variant'), isFalse);
    expect(item.containsKey('addons'), isFalse);
  });

  OrderRepository repo(http.Response Function(http.Request) reply,
      {void Function(Map<String, dynamic>)? onBody}) {
    return OrderRepository(ApiClient(
      client: MockClient((request) async {
        if (onBody != null && request.body.isNotEmpty) {
          onBody(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return reply(request);
      }),
    ));
  }

  test('a refused order throws with the server reason, never a fake order',
      () async {
    final r = repo((_) => http.Response(
        jsonEncode({'message': 'That coupon code is not valid.'}), 400));

    await expectLater(
      r.createTicket(items: const [], subtotal: 100, totalAmount: 113),
      throwsA(isA<ApiException>().having(
          (e) => e.message, 'message', 'That coupon code is not valid.')),
    );
  });

  test('an unreachable server is an error, not a placed order', () async {
    final r = OrderRepository(ApiClient(
      client: MockClient((_) async => throw http.ClientException('offline')),
    ));
    await expectLater(
      r.createTicket(items: const [], subtotal: 100, totalAmount: 113),
      throwsA(anything),
    );
  });

  test('the order body uses the ticket API field names', () async {
    Map<String, dynamic>? sent;
    final r = repo(
      (_) => http.Response(
          jsonEncode({'response': {'_id': 't1', 'status': 'pending'}}), 200),
      onBody: (b) => sent = b,
    );

    final order = await r.createTicket(
      items: [
        CartItem(id: 'l1', product: product, quantity: 1).toApiItem(),
      ],
      subtotal: 100,
      totalAmount: 113,
      spot: 'A1',
      paymentMethod: 'cash',
      note: 'no onions',
      offerCode: 'DASHAIN',
      couponCodes: const ['SAVE10'],
    );

    expect(order.id, 't1');
    expect(sent!['total'], 100);
    expect(sent!['grandTotal'], 113);
    expect(sent!['offerCode'], 'DASHAIN');
    expect(sent!['couponCodes'], ['SAVE10']);
    expect(sent!['notes'], 'no onions');
    expect(sent!['paidStatus'], 'unpaid');
    // No dry run: the endpoint has none, and a table's call would add to
    // its open bill. And no discount: the server works that out itself.
    expect(sent!.containsKey('dryRun'), isFalse);
    expect(sent!.containsKey('discount'), isFalse);
  });

  test('VAT is only charged on items the POS marks taxable', () {
    const taxable = ProductModel(
      id: 'a',
      name: 'Fries',
      emoji: 'x',
      price: 300,
      category: 'Food',
      description: '',
    );
    const exempt = ProductModel(
      id: 'b',
      name: 'Burger',
      emoji: 'x',
      price: 150,
      category: 'Food',
      description: '',
      isTaxable: false,
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(cartProvider.notifier)
      ..addItem(product: taxable)
      ..addItem(product: exempt);

    // 13% of the fries alone, not of the whole 450.
    expect(container.read(cartVatProvider), 39);
    expect(container.read(cartGrandTotalProvider), 489);
  });
}
