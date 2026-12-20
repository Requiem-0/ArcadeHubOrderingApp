// lib/features/cart/cart_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants.dart';
import '../../core/models/promotion.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/promotion_repository.dart';
import '../catalogue/data/product_model.dart';

/// Represents a distinct line-item in the cart (product + specific variant + chosen add-ons)
class CartItem {
  final String id;
  final ProductModel product;
  final ProductVariant? variant;
  final Map<String, int> addons; // addonId -> quantity
  final int quantity;

  const CartItem({
    required this.id,
    required this.product,
    this.variant,
    this.addons = const {},
    required this.quantity,
  });

  /// Base price of the product or specific variant
  double get itemPrice => variant?.price ?? product.effectivePrice;

  /// Total price of all selected add-ons for a single unit
  double get addonsPrice {
    double sum = 0.0;
    addons.forEach((addonId, qty) {
      try {
        final a = product.addons.firstWhere((x) => x.id == addonId);
        sum += a.price * qty;
      } catch (_) {}
    });
    return sum;
  }

  /// Unit price (variant base price + add-ons)
  double get unitPrice => itemPrice + addonsPrice;

  /// Total price for this line item (unit price * quantity)
  double get totalPrice => unitPrice * quantity;

  /// Display name including variant if applicable (e.g. "Brownie (Chocolate brownie)")
  String get displayName {
    if (variant != null && variant!.label.isNotEmpty) {
      return '${product.name} (${variant!.label})';
    }
    return product.name;
  }

  /// Human-readable summary of add-ons
  String? get addonsDescription {
    if (addons.isEmpty) return null;
    final parts = <String>[];
    addons.forEach((addonId, qty) {
      try {
        final a = product.addons.firstWhere((x) => x.id == addonId);
        parts.add('${a.name}${qty > 1 ? ' x$qty' : ''}');
      } catch (_) {}
    });
    return parts.isEmpty ? null : parts.join(', ');
  }

  CartItem copyWith({
    int? quantity,
  }) {
    return CartItem(
      id: id,
      product: product,
      variant: variant,
      addons: addons,
      quantity: quantity ?? this.quantity,
    );
  }

  /// Payload shape accepted by `/api/offers/validate`, `/api/coupons/validate`,
  /// and `/api/ticket`.
  Map<String, dynamic> toApiItem() => {
        'product': product.id,
        'productId': product.id,
        'productName': displayName,
        'name': displayName,
        'quantity': quantity,
        'qty': quantity,
        'unitPrice': unitPrice,
        'price': unitPrice,
        if (variant != null && variant!.id.isNotEmpty) 'variant': variant!.id,
        if (variant != null && variant!.id.isNotEmpty) 'variantId': variant!.id,
        if (variant != null && variant!.label.isNotEmpty)
          'variantLabel': variant!.label,
        if (addons.isNotEmpty) 'addons': addons,
        if (addonsDescription != null) 'note': addonsDescription,
      };
}

/// Cart state notifier holding a map of lineItemId -> CartItem
class CartNotifier extends StateNotifier<Map<String, CartItem>> {
  CartNotifier() : super({});

  static String generateId({
    required String productId,
    String? variantId,
    Map<String, int>? addons,
  }) {
    final v = variantId ?? 'std';
    final sortedAddons = (addons?.entries.toList() ?? [])
      ..sort((a, b) => a.key.compareTo(b.key));
    final addonStr = sortedAddons.map((e) => '${e.key}:${e.value}').join(',');
    return '$productId::$v::$addonStr';
  }

  /// Add a customized product line item with its variant and add-ons
  void addItem({
    required ProductModel product,
    ProductVariant? variant,
    Map<String, int> addons = const {},
    int quantity = 1,
  }) {
    if (quantity <= 0) return;
    final lineId = generateId(
      productId: product.id,
      variantId: variant?.id,
      addons: addons,
    );

    if (state.containsKey(lineId)) {
      final existing = state[lineId]!;
      state = {
        ...state,
        lineId: existing.copyWith(quantity: existing.quantity + quantity),
      };
    } else {
      state = {
        ...state,
        lineId: CartItem(
          id: lineId,
          product: product,
          variant: variant,
          addons: Map.from(addons),
          quantity: quantity,
        ),
      };
    }
  }

  /// Quick-add support for catalogue grids
  void add(String productId, [ProductModel? fallbackProduct]) {
    // If an item with this product already exists in cart, increment the first one
    final matching = state.values.where((item) => item.product.id == productId).toList();
    if (matching.isNotEmpty) {
      increment(matching.first.id);
    } else if (fallbackProduct != null) {
      final defaultVariant = fallbackProduct.variants.isNotEmpty
          ? fallbackProduct.variants.first
          : null;
      addItem(
        product: fallbackProduct,
        variant: defaultVariant,
      );
    }
  }

  void increment(String lineItemId) {
    if (state.containsKey(lineItemId)) {
      final item = state[lineItemId]!;
      state = {
        ...state,
        lineItemId: item.copyWith(quantity: item.quantity + 1),
      };
    }
  }

  void decrement(String lineItemId) {
    if (state.containsKey(lineItemId)) {
      final item = state[lineItemId]!;
      if (item.quantity <= 1) {
        removeLineItem(lineItemId);
      } else {
        state = {
          ...state,
          lineItemId: item.copyWith(quantity: item.quantity - 1),
        };
      }
    }
  }

  void remove(String productId) {
    final matching = state.values.where((item) => item.product.id == productId).toList();
    if (matching.isNotEmpty) {
      decrement(matching.first.id);
    }
  }

  void removeLineItem(String lineItemId) {
    final updated = Map<String, CartItem>.from(state);
    updated.remove(lineItemId);
    state = updated;
  }

  void setQty(String lineItemId, int qty) {
    if (qty <= 0) {
      removeLineItem(lineItemId);
    } else if (state.containsKey(lineItemId)) {
      state = {
        ...state,
        lineItemId: state[lineItemId]!.copyWith(quantity: qty),
      };
    }
  }

  void clear() => state = {};

  int get totalItems => state.values.fold(0, (sum, item) => sum + item.quantity);

  /// Returns total quantity of all variants of a product in the cart
  int getProductQuantity(String productId) => state.values
      .where((item) => item.product.id == productId)
      .fold(0, (sum, item) => sum + item.quantity);
}

final cartProvider =
    StateNotifierProvider<CartNotifier, Map<String, CartItem>>((ref) {
  return CartNotifier();
});

/// Derived: total item count (for badge)
final cartCountProvider = Provider<int>((ref) {
  return ref.watch(cartProvider).values.fold(0, (sum, item) => sum + item.quantity);
});

/// Derived: Cart subtotal (sum of item totalPrice across all variants & addons)
final cartSubtotalProvider = Provider<double>((ref) {
  final cart = ref.watch(cartProvider);
  return cart.values.fold(0.0, (sum, item) => sum + item.totalPrice);
});

/// Active promo / coupon state for the cart & checkout.
class CartPromoState {
  final List<String> couponCodes;
  final List<CouponValidationItem> appliedCoupons;
  final String? offerCode;
  final String? offerName;
  final double couponDiscount;
  final double offerDiscount;
  final String? errorMessage;
  final bool isValidating;

  const CartPromoState({
    this.couponCodes = const [],
    this.appliedCoupons = const [],
    this.offerCode,
    this.offerName,
    this.couponDiscount = 0.0,
    this.offerDiscount = 0.0,
    this.errorMessage,
    this.isValidating = false,
  });

  double get totalDiscount => couponDiscount + offerDiscount;

  bool get hasAnyCode => couponCodes.isNotEmpty || offerCode != null;

  CartPromoState copyWith({
    List<String>? couponCodes,
    List<CouponValidationItem>? appliedCoupons,
    String? offerCode,
    bool clearOfferCode = false,
    String? offerName,
    bool clearOfferName = false,
    double? couponDiscount,
    double? offerDiscount,
    String? errorMessage,
    bool clearError = false,
    bool? isValidating,
  }) {
    return CartPromoState(
      couponCodes: couponCodes ?? this.couponCodes,
      appliedCoupons: appliedCoupons ?? this.appliedCoupons,
      offerCode: clearOfferCode ? null : (offerCode ?? this.offerCode),
      offerName: clearOfferName ? null : (offerName ?? this.offerName),
      couponDiscount: couponDiscount ?? this.couponDiscount,
      offerDiscount: offerDiscount ?? this.offerDiscount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isValidating: isValidating ?? this.isValidating,
    );
  }
}

class CartPromoNotifier extends StateNotifier<CartPromoState> {
  final Ref _ref;

  CartPromoNotifier(this._ref) : super(const CartPromoState());

  List<Map<String, dynamic>> _apiItems() {
    return _ref.read(cartProvider).values.map((e) => e.toApiItem()).toList();
  }

  /// Apply a user-entered code: checks `POST /api/coupons/validate` first;
  /// if no coupon matches, checks `POST /api/offers/validate` with `code`.
  Future<bool> applyCode(String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return false;

    final items = _apiItems();
    if (items.isEmpty) {
      state = state.copyWith(errorMessage: 'Add items to your cart first.');
      return false;
    }

    if (state.couponCodes.contains(code) || state.offerCode == code) {
      state = state.copyWith(errorMessage: 'Code $code is already applied.');
      return false;
    }

    state = state.copyWith(isValidating: true, clearError: true);
    final promoRepo = _ref.read(promotionRepositoryProvider);

    // 1. Try coupons first (supports stacking multiple coupon codes)
    final candidateCodes = [...state.couponCodes, code];
    final couponRes = await promoRepo.validateCoupons(
      items: items,
      codes: candidateCodes,
      code: code,
    );

    if (couponRes.applied) {
      state = state.copyWith(
        couponCodes: candidateCodes,
        appliedCoupons: couponRes.coupons,
        couponDiscount: couponRes.discount,
        isValidating: false,
        clearError: true,
      );
      return true;
    }

    // 2. Fallback: try promo-code offer via POST /api/offers/validate
    final offerRes = await promoRepo.validateOffer(
      items: items,
      code: code,
    );

    if (offerRes.applied) {
      state = state.copyWith(
        offerCode: code,
        offerName: offerRes.offerName ?? code,
        offerDiscount: offerRes.discount,
        isValidating: false,
        clearError: true,
      );
      return true;
    }

    state = state.copyWith(
      isValidating: false,
      errorMessage: offerRes.reason ??
          couponRes.reason ??
          'Invalid or ineligible promo code.',
    );
    return false;
  }

  Future<void> removeCoupon(String code) async {
    final remaining = state.couponCodes.where((c) => c != code).toList();
    if (remaining.isEmpty) {
      state = state.copyWith(
        couponCodes: const [],
        appliedCoupons: const [],
        couponDiscount: 0.0,
        clearError: true,
      );
      return;
    }

    final items = _apiItems();
    if (items.isEmpty) {
      state = state.copyWith(
        couponCodes: remaining,
        appliedCoupons: const [],
        couponDiscount: 0.0,
        clearError: true,
      );
      return;
    }

    state = state.copyWith(isValidating: true, clearError: true);
    final res = await _ref.read(promotionRepositoryProvider).validateCoupons(
          items: items,
          codes: remaining,
          code: remaining.last,
        );
    if (res.applied) {
      state = state.copyWith(
        couponCodes: remaining,
        appliedCoupons: res.coupons,
        couponDiscount: res.discount,
        isValidating: false,
      );
    } else {
      state = state.copyWith(
        couponCodes: const [],
        appliedCoupons: const [],
        couponDiscount: 0.0,
        isValidating: false,
      );
    }
  }

  Future<void> removeOfferCode() async {
    state = state.copyWith(
      clearOfferCode: true,
      clearOfferName: true,
      offerDiscount: 0.0,
      clearError: true,
    );
    await refreshForCart();
  }

  /// Re-evaluates automatic offer & any applied codes when cart changes.
  Future<void> refreshForCart() async {
    final items = _apiItems();
    if (items.isEmpty) {
      clear();
      return;
    }
    final isLoggedIn = await _ref.read(authRepositoryProvider).isLoggedIn();
    if (!isLoggedIn) return;

    final promoRepo = _ref.read(promotionRepositoryProvider);

    // Re-validate applied coupons if any
    if (state.couponCodes.isNotEmpty) {
      final cRes = await promoRepo.validateCoupons(
        items: items,
        codes: state.couponCodes,
        code: state.couponCodes.last,
      );
      if (cRes.applied) {
        state = state.copyWith(
          appliedCoupons: cRes.coupons,
          couponDiscount: cRes.discount,
        );
      } else {
        state = state.copyWith(
          couponCodes: const [],
          appliedCoupons: const [],
          couponDiscount: 0.0,
        );
      }
    }

    // Validate promo-code offer or best automatic offer (no code)
    final oRes = await promoRepo.validateOffer(
      items: items,
      code: state.offerCode,
    );
    if (oRes.applied) {
      state = state.copyWith(
        offerDiscount: oRes.discount,
        offerName: oRes.offerName ?? state.offerCode ?? 'Automatic Offer',
      );
    } else if (state.offerCode == null) {
      state = state.copyWith(
        offerDiscount: 0.0,
        clearOfferName: true,
      );
    }
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  void clear() {
    state = const CartPromoState();
  }
}

final cartPromoProvider =
    StateNotifierProvider<CartPromoNotifier, CartPromoState>((ref) {
  return CartPromoNotifier(ref);
});

/// Derived: Cart VAT amount (taxable * VAT rate)
final cartVatProvider = Provider<double>((ref) {
  final subtotal = ref.watch(cartSubtotalProvider);
  final promoDiscount = ref.watch(cartPromoProvider).totalDiscount;
  final activeDiscount = AppConstants.isDiscountActiveNow();
  final discountAmount = promoDiscount > 0
      ? promoDiscount
      : (activeDiscount
          ? (subtotal * ((AppConstants.discountPercentage ?? 10) / 100))
              .roundToDouble()
          : 0.0);
  final taxable = (subtotal - discountAmount).clamp(0.0, double.infinity);
  return (taxable * AppConstants.vatRate).roundToDouble();
});

/// Derived: Cart grand total (subtotal - discount + VAT)
final cartGrandTotalProvider = Provider<double>((ref) {
  final subtotal = ref.watch(cartSubtotalProvider);
  final promoDiscount = ref.watch(cartPromoProvider).totalDiscount;
  final activeDiscount = AppConstants.isDiscountActiveNow();
  final discountAmount = promoDiscount > 0
      ? promoDiscount
      : (activeDiscount
          ? (subtotal * ((AppConstants.discountPercentage ?? 10) / 100))
              .roundToDouble()
          : 0.0);
  final vat = ref.watch(cartVatProvider);
  return ((subtotal - discountAmount).clamp(0.0, double.infinity)) + vat;
});
