import 'dart:convert';

import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/core/network/api_client.dart';
import 'package:arcadehuborderingapp/core/repositories/order_repository.dart';
import 'package:arcadehuborderingapp/features/cart/cart_provider.dart';
import 'package:arcadehuborderingapp/features/catalogue/data/product_model.dart';
import 'package:arcadehuborderingapp/features/checkout/checkout_screen.dart';
import 'package:arcadehuborderingapp/features/checkout/order_success_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const burger = ProductModel(
    id: 'p1',
    name: 'Burger',
    emoji: 'x',
    price: 150,
    category: 'Food',
    description: '',
  );

  /// Checkout against a pretend server. [reply] answers the order POST, and
  /// every body sent is kept in [sent].
  Future<ProviderContainer> pumpCheckout(
    WidgetTester tester,
    http.Response Function(http.Request) reply,
    List<Map<String, dynamic>> sent,
  ) async {
    tester.view.physicalSize = const Size(700, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = OrderRepository(ApiClient(
      client: MockClient((request) async {
        if (request.body.isNotEmpty) {
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return reply(request);
      }),
    ));
    final container = ProviderContainer(
      overrides: [orderRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.read(cartProvider.notifier).addItem(product: burger, quantity: 2);

    final router = GoRouter(
      initialLocation: '/checkout',
      routes: [
        GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
        GoRoute(
            path: '/order-success',
            builder: (_, _) => const OrderSuccessScreen()),
        GoRoute(path: '/cart', builder: (_, _) => const Scaffold()),
      ],
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    return container;
  }

  testWidgets('placing an order sends the ticket and clears the cart',
      (tester) async {
    final sent = <Map<String, dynamic>>[];
    final container = await pumpCheckout(
      tester,
      (_) => http.Response(
          jsonEncode({'response': {'_id': 't1', 'status': 'pending'}}), 200),
      sent,
    );

    await tester.tap(find.text('Place Order'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(sent, hasLength(1));
    final body = sent.single;
    final line = (body['items'] as List).single as Map<String, dynamic>;
    expect(line['product'], 'p1');
    expect(line['quantity'], 2);
    expect(line.containsKey('productId'), isFalse);
    expect(body['total'], 300);
    expect(container.read(cartProvider), isEmpty);
    expect(find.byType(OrderSuccessScreen), findsOneWidget);
  });

  testWidgets('a refused order keeps the cart and says why', (tester) async {
    final sent = <Map<String, dynamic>>[];
    final container = await pumpCheckout(
      tester,
      (_) => http.Response(
          jsonEncode({'message': 'This table already has an open bill.'}),
          400),
      sent,
    );

    await tester.tap(find.text('Place Order'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // Still on checkout with the items, never on the success screen.
    expect(find.byType(OrderSuccessScreen), findsNothing);
    expect(container.read(cartProvider), isNotEmpty);
    expect(find.text('This table already has an open bill.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
