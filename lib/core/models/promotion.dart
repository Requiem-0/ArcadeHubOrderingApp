// lib/core/models/promotion.dart
import '../constants.dart';

class PromotionModel {
  final String id;
  final String title;
  final String description;
  final double? discountPercentage;
  final String? timeRestriction;

  const PromotionModel({
    required this.id,
    required this.title,
    required this.description,
    this.discountPercentage,
    this.timeRestriction,
  });
}

/// Automatic (no-code) live offer returned by `GET /api/offers`.
class LiveOffer {
  final String id;
  final String name;
  final String description;
  final String type; // 'percent' or 'amount' / 'free'
  final double value;
  final List<String> products;
  final List<String> variants;
  final String? freeVariant;
  final String? image;
  final double minSpend;

  /// Set when the offer has to be entered as a promo code.
  final String? code;

  const LiveOffer({
    required this.id,
    required this.name,
    required this.description,
    required this.type,
    required this.value,
    this.products = const [],
    this.variants = const [],
    this.freeVariant,
    this.image,
    this.minSpend = 0,
    this.code,
  });

  bool get isWholeBill => products.isEmpty && variants.isEmpty;

  String? get imageUrl => AppConstants.resolveImageUrl(image);

  String get badgeLabel {
    if (type.toLowerCase() == 'percent') {
      final v = value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toStringAsFixed(1);
      return '$v% OFF';
    }
    if (value > 0) {
      return '${AppConstants.currency} ${value.toStringAsFixed(0)} OFF';
    }
    return 'OFFER';
  }

  factory LiveOffer.fromJson(Map<String, dynamic> json) {
    return LiveOffer(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Special Offer',
      description: json['description']?.toString() ?? '',
      type: json['type']?.toString() ?? 'percent',
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      products: (json['products'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      variants: (json['variants'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      freeVariant: json['freeVariant']?.toString(),
      image: json['image']?.toString(),
      minSpend: (json['minSpend'] as num?)?.toDouble() ?? 0,
      code: (json['code']?.toString() ?? '').isEmpty
          ? null
          : json['code'].toString(),
    );
  }
}

/// Promotional banner image returned by `GET /api/promo-images`.
class PromoBanner {
  final String id;
  final String? imageUrl;
  final String? adminName;
  final DateTime? createdAt;

  const PromoBanner({
    required this.id,
    this.imageUrl,
    this.adminName,
    this.createdAt,
  });

  factory PromoBanner.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['imageUrl']?.toString() ?? json['image']?.toString();
    final admin = json['admin'];
    return PromoBanner(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      imageUrl: AppConstants.resolveImageUrl(rawUrl),
      adminName: admin is Map ? admin['name']?.toString() : null,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

/// Result from `POST /api/offers/validate`.
class OfferValidationResult {
  final bool applied;
  final double discount;
  final String? reason;
  final String? offerId;
  final String? offerName;
  final String? offerCode;

  const OfferValidationResult({
    required this.applied,
    required this.discount,
    this.reason,
    this.offerId,
    this.offerName,
    this.offerCode,
  });

  factory OfferValidationResult.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final offer = data['offer'] is Map<String, dynamic>
        ? data['offer'] as Map<String, dynamic>
        : null;

    return OfferValidationResult(
      applied: data['applied'] as bool? ?? false,
      discount: (data['discount'] as num?)?.toDouble() ?? 0.0,
      reason: data['reason']?.toString(),
      offerId: offer?['offerId']?.toString() ?? offer?['_id']?.toString(),
      offerName: offer?['name']?.toString(),
      offerCode: offer?['code']?.toString(),
    );
  }
}

class CouponValidationItem {
  final String couponId;
  final String name;
  final String code;
  final double discount;

  const CouponValidationItem({
    required this.couponId,
    required this.name,
    required this.code,
    required this.discount,
  });

  factory CouponValidationItem.fromJson(Map<String, dynamic> json) {
    return CouponValidationItem(
      couponId: json['couponId']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      discount: (json['discount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Result from `POST /api/coupons/validate`.
class CouponValidationResult {
  final bool applied;
  final double discount;
  final String? reason;
  final String? failedCode;
  final List<CouponValidationItem> coupons;

  const CouponValidationResult({
    required this.applied,
    required this.discount,
    this.reason,
    this.failedCode,
    this.coupons = const [],
  });

  factory CouponValidationResult.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final rawCoupons = data['coupons'] as List? ?? const [];
    return CouponValidationResult(
      applied: data['applied'] as bool? ?? false,
      discount: (data['discount'] as num?)?.toDouble() ?? 0.0,
      reason: data['reason']?.toString(),
      failedCode: data['failedCode']?.toString(),
      coupons: rawCoupons
          .whereType<Map<String, dynamic>>()
          .map(CouponValidationItem.fromJson)
          .toList(),
    );
  }
}
