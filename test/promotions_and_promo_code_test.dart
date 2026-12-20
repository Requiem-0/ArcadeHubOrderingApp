import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:arcadehuborderingapp/core/brandkit/app_theme.dart';
import 'package:arcadehuborderingapp/core/models/promotion.dart';
import 'package:arcadehuborderingapp/core/repositories/order_repository.dart';
import 'package:arcadehuborderingapp/core/repositories/promotion_repository.dart';
import 'package:arcadehuborderingapp/features/cart/cart_provider.dart';
import 'package:arcadehuborderingapp/features/cart/widgets/promo_code_box.dart';
import 'package:arcadehuborderingapp/features/catalogue/data/product_model.dart';
import 'package:arcadehuborderingapp/features/home/widgets/offer_slider.dart';

class _FakePromoRepo extends PromotionRepository {
  final CouponValidationResult Function(List<String>? codes, String? code)?
      onValidateCoupons;
  final OfferValidationResult Function(String? code)? onValidateOffer;

  _FakePromoRepo({this.onValidateCoupons, this.onValidateOffer}) : super(null);

  @override
  Future<CouponValidationResult> validateCoupons({
    required List<Map<String, dynamic>> items,
    List<String>? codes,
    String? code,
    String? businessId,
  }) async {
    return onValidateCoupons?.call(codes, code) ??
        const CouponValidationResult(applied: false, discount: 0);
  }

  @override
  Future<OfferValidationResult> validateOffer({
    required List<Map<String, dynamic>> items,
    String? code,
    String? businessId,
  }) async {
    return onValidateOffer?.call(code) ??
        const OfferValidationResult(applied: false, discount: 0);
  }
}

const _sampleProduct = ProductModel(
  id: '665f1c2a9b1e4a0012a3b4d1',
  name: 'Loaded Fries',
  emoji: '🍟',
  price: 250,
  category: 'Snacks',
  description: 'Crispy fries',
);

void main() {
  group('API model parsing', () {
    test('parses LiveOffer from /api/offers', () {
      final offer = LiveOffer.fromJson({
        '_id': 'offerId',
        'name': 'Weekend 10% Off',
        'description': '10% off gummies',
        'type': 'percent',
        'value': 10,
        'products': ['productId1'],
        'variants': ['variantId1'],
        'freeVariant': null,
        'image': 'https://example.com/banner.jpg',
      });

      expect(offer.id, 'offerId');
      expect(offer.name, 'Weekend 10% Off');
      expect(offer.badgeLabel, '10% OFF');
      expect(offer.isWholeBill, isFalse);
      expect(offer.imageUrl, 'https://example.com/banner.jpg');
    });

    test('parses PromoBanner from /api/promo-images', () {
      final banner = PromoBanner.fromJson({
        '_id': 'bannerId',
        'imageUrl': 'https://api.example.com/uploads/banner.jpg',
        'admin': {'_id': 'adminId', 'name': 'Admin Name'},
        'createdAt': '2026-12-07T09:00:00.000Z',
      });

      expect(banner.id, 'bannerId');
      expect(banner.imageUrl, 'https://api.example.com/uploads/banner.jpg');
      expect(banner.adminName, 'Admin Name');
    });

    test('parses OfferValidationResult from /api/offers/validate', () {
      final res = OfferValidationResult.fromJson({
        'status': 'success',
        'data': {
          'applied': true,
          'discount': 50,
          'reason': null,
          'offer': {
            'offerId': '6ab9f3fd2b5804edc1b852df',
            'name': 'Christmas 10% off',
            'code': 'CHRISTMAS10',
          },
        },
      });

      expect(res.applied, isTrue);
      expect(res.discount, 50);
      expect(res.offerName, 'Christmas 10% off');
      expect(res.offerCode, 'CHRISTMAS10');
    });

    test('parses CouponValidationResult from /api/coupons/validate', () {
      final res = CouponValidationResult.fromJson({
        'applied': true,
        'discount': 9.21,
        'reason': null,
        'failedCode': null,
        'coupons': [
          {
            'couponId': '6b030791987a1f7c574dede0',
            'name': 'Save 30%',
            'code': 'SAVE30',
            'discount': 9.21,
          }
        ],
      });

      expect(res.applied, isTrue);
      expect(res.discount, 9.21);
      expect(res.coupons.single.code, 'SAVE30');
    });

    test('parses TicketQuote from dryRun /api/ticket', () {
      final quote = TicketQuote.fromJson({
        'couponSaving': 30,
        'offerSaving': 20,
        'taxAmount': 58.5,
        'grandTotal': 508.5,
      });

      expect(quote.couponSaving, 30);
      expect(quote.offerSaving, 20);
      expect(quote.totalSaving, 50);
      expect(quote.taxAmount, 58.5);
      expect(quote.grandTotal, 508.5);
    });
  });

  group('CartPromoNotifier', () {
    test('checks coupon first, then falls back to offer code', () async {
      final repo = _FakePromoRepo(
        onValidateCoupons: (codes, code) {
          if (code == 'SAVE10') {
            return const CouponValidationResult(
              applied: true,
              discount: 25,
              coupons: [
                CouponValidationItem(
                  couponId: 'c1',
                  name: 'Save 10%',
                  code: 'SAVE10',
                  discount: 25,
                ),
              ],
            );
          }
          return const CouponValidationResult(
            applied: false,
            discount: 0,
            reason: 'Coupon not found',
          );
        },
        onValidateOffer: (code) {
          if (code == 'CHRISTMAS10') {
            return const OfferValidationResult(
              applied: true,
              discount: 50,
              offerId: 'o1',
              offerName: 'Christmas 10% off',
              offerCode: 'CHRISTMAS10',
            );
          }
          return const OfferValidationResult(
            applied: false,
            discount: 0,
            reason: 'Minimum spend not met',
          );
        },
      );

      final container = ProviderContainer(
        overrides: [promotionRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container.read(cartProvider.notifier).addItem(
            product: _sampleProduct,
            quantity: 2,
          );

      // 1. Apply coupon
      final okCoupon =
          await container.read(cartPromoProvider.notifier).applyCode('save10');
      expect(okCoupon, isTrue);
      expect(container.read(cartPromoProvider).couponCodes, ['SAVE10']);
      expect(container.read(cartPromoProvider).couponDiscount, 25);

      // 2. Apply offer code (not a coupon -> falls back to /offers/validate)
      final okOffer = await container
          .read(cartPromoProvider.notifier)
          .applyCode('christmas10');
      expect(okOffer, isTrue);
      expect(container.read(cartPromoProvider).offerCode, 'CHRISTMAS10');
      expect(container.read(cartPromoProvider).totalDiscount, 75);

      // 3. Invalid code shows backend reason
      final bad =
          await container.read(cartPromoProvider.notifier).applyCode('NOPE');
      expect(bad, isFalse);
      expect(
        container.read(cartPromoProvider).errorMessage,
        'Minimum spend not met',
      );
    });
  });

  group('Widgets', () {
    testWidgets('OfferSlider renders promo banners and live offers',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            promoBannersProvider.overrideWith((_) async => const [
                  PromoBanner(
                    id: 'b1',
                    imageUrl: 'https://example.com/banner.jpg',
                  ),
                ]),
            liveOffersProvider.overrideWith((_) async => const [
                  LiveOffer(
                    id: 'o1',
                    name: 'Weekend 10% Off',
                    description: '10% off whole bill',
                    type: 'percent',
                    value: 10,
                  ),
                ]),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: OfferSlider()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('Offers'), findsOneWidget);
      expect(find.text('Weekend 10% Off'), findsOneWidget);
      expect(find.text('10% OFF'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PromoCodeBox applies code and renders chip', (tester) async {
      final repo = _FakePromoRepo(
        onValidateCoupons: (_, code) => const CouponValidationResult(
          applied: true,
          discount: 50,
          coupons: [
            CouponValidationItem(
              couponId: 'c1',
              name: 'Save 50',
              code: 'SAVE50',
              discount: 50,
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [promotionRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  return Column(
                    children: [
                      ElevatedButton(
                        onPressed: () => ref
                            .read(cartProvider.notifier)
                            .addItem(product: _sampleProduct, quantity: 1),
                        child: const Text('Add'),
                      ),
                      const PromoCodeBox(),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Add'));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'SAVE50');
      await tester.tap(find.text('Apply'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('SAVE50 (-NPR 50)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
