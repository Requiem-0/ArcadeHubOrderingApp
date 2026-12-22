import 'package:arcadehuborderingapp/core/constants.dart';
import 'package:arcadehuborderingapp/core/models/tax_settings.dart';
import 'package:arcadehuborderingapp/features/cart/cart_provider.dart';
import 'package:arcadehuborderingapp/features/catalogue/data/product_model.dart';
import 'package:flutter_test/flutter_test.dart';

// The figures below come from a real ticket on the beta server:
// Burger 150 + Fries (chilli) 300 + Sandwich 150 + cheese 50, with the
// "Easter" offer (60 off). The server stored subtotal 575, grand total 608.15.
const burger = ProductModel(
  id: 'burger',
  name: 'Burger',
  emoji: 'x',
  price: 150,
  category: 'Food',
  description: '',
  isTaxable: false,
  discountsApplyAlways: false,
  discounts: [ProductDiscount(id: 'd', name: '99', rate: 99, isEnabled: false)],
);
const fries = ProductModel(
  id: 'fries',
  name: 'Fries',
  emoji: 'x',
  price: 0,
  category: 'Food',
  description: '',
  discounts: [ProductDiscount(id: 'd', name: '5', rate: 5)],
  variants: [ProductVariant(id: 'v', label: 'Chilli', price: 300)],
);
const sandwich = ProductModel(
  id: 'sand',
  name: 'Sandwich',
  emoji: 'x',
  price: 150,
  category: 'Food',
  description: '',
  isTaxable: false,
  addons: [ProductAddon(id: 'cheese', name: 'Cheese', price: 50)],
);
const bolognese = ProductModel(
  id: 'bolo',
  name: 'Bolognese',
  emoji: 'x',
  price: 700,
  category: 'Food',
  description: '',
  discounts: [
    ProductDiscount(id: 'd', name: '100', rate: 100, type: 'fixed'),
  ],
);

CartItem line(ProductModel p, {ProductVariant? variant, Map<String, int>? addons}) =>
    CartItem(
      id: p.id,
      product: p,
      variant: variant,
      addons: addons ?? const {},
      quantity: 1,
    );

void main() {
  const vat = TaxSettings(rate: 0.13);

  test('matches the live ticket: 635 less 60 offer, tax 33.15, total 608.15', () {
    final p = CartPricing.of(
      [
        line(burger),
        line(fries, variant: fries.variants.first),
        line(sandwich, addons: {'cheese': 1}),
      ],
      discount: 60,
      taxSettings: vat,
    );
    expect(p.subtotal, 635);
    expect(p.discount, 60);
    expect(p.tax, 33.15);
    expect(p.grandTotal, 608.15);
  });

  test('product discounts: percent on a variant, fixed amount, selective skipped', () {
    expect(fries.discountedPrice(300), 285);
    expect(bolognese.effectivePrice, 600);
    expect(burger.effectivePrice, 150);
  });

  test('no offer: tax only on taxable lines', () {
    final p = CartPricing.of(
      [line(bolognese), line(burger)],
      discount: 0,
      taxSettings: vat,
    );
    expect(p.subtotal, 750);
    expect(p.tax, 78);
    expect(p.grandTotal, 828);
  });

  test('add-ons are untaxed unless the venue taxes them', () {
    const addonFood = ProductModel(
      id: 'f',
      name: 'Fries',
      emoji: 'x',
      price: 100,
      category: 'Food',
      description: '',
      addons: [ProductAddon(id: 'a', name: 'Dip', price: 100)],
    );
    final cart = [line(addonFood, addons: {'a': 1})];
    expect(CartPricing.of(cart, discount: 0, taxSettings: vat).tax, 13);
    expect(
      CartPricing.of(
        cart,
        discount: 0,
        taxSettings: const TaxSettings(rate: 0.13, taxesAddons: true),
      ).tax,
      26,
    );
  });

  test('inclusive tax is already in the total', () {
    final p = CartPricing.of(
      [line(bolognese)],
      discount: 0,
      taxSettings: const TaxSettings(rate: 0.13, inclusive: true),
    );
    expect(p.grandTotal, 600);
    expect(p.tax, closeTo(69.03, 0.01));
  });

  test('a discount larger than the bill cannot make it negative', () {
    final p = CartPricing.of([line(burger)], discount: 999, taxSettings: vat);
    expect(p.discount, 150);
    expect(p.grandTotal, 0);
  });

  test('TaxSettings reads the POS document and falls back when empty', () {
    final s = TaxSettings.fromJson({
      'data': {
        'tax': [
          {
            'taxes': [
              {'name': 'Vat', 'rate': 13, 'isEnabled': true},
              {'name': 'Off', 'rate': 10, 'isEnabled': false},
            ],
            'taxSettings': {'mode': 'exclusive', 'isAddonTaxEnabled': false},
          },
        ],
      },
    });
    expect(s.rate, 0.13);
    expect(s.inclusive, false);
    expect(s.taxesAddons, false);
    expect(TaxSettings.fromJson({'data': {'tax': []}}).rate, AppConstants.vatRate);
    expect(TaxSettings.fromJson(null).rate, AppConstants.vatRate);
  });

  test('amount drops .00 and keeps real cents', () {
    expect(AppConstants.amount(608), '608');
    expect(AppConstants.amount(608.15), '608.15');
    expect(AppConstants.formatPrice(285), '${AppConstants.currency} 285');
  });
}
