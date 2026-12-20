// lib/core/repositories/promotion_repository.dart
import 'dart:developer' as dev;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants.dart';
import '../models/promotion.dart';
import '../network/api_client.dart';

class PromotionRepository {
  final ApiClient? _client;

  PromotionRepository([this._client]);

  /// `GET /api/offers?businessId=...` — live automatic (no-code) offers.
  Future<List<LiveOffer>> getLiveOffers({String? businessId}) async {
    if (_client == null) return const [];
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final response = await _client.get(
        '/offers',
        queryParams: {'businessId': targetBizId},
      );
      final data = response is Map && response['data'] is Map
          ? response['data'] as Map
          : (response is Map ? response : const {});
      final rawList = data['offers'] as List? ?? const [];
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(LiveOffer.fromJson)
          .toList();
    } catch (e) {
      dev.log('Error fetching live offers: $e', name: 'PromotionRepository');
      return const [];
    }
  }

  /// `GET /api/promo-images?businessId=...` — admin-uploaded promo banners.
  Future<List<PromoBanner>> getPromoImages({String? businessId}) async {
    if (_client == null) return const [];
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final response = await _client.get(
        '/promo-images',
        queryParams: {'businessId': targetBizId},
      );
      final data = response is Map && response['data'] is Map
          ? response['data'] as Map
          : (response is Map ? response : const {});
      final rawList = data['images'] as List? ?? const [];
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(PromoBanner.fromJson)
          .where((b) => b.imageUrl != null && b.imageUrl!.isNotEmpty)
          .toList();
    } catch (e) {
      dev.log('Error fetching promo images: $e', name: 'PromotionRepository');
      return const [];
    }
  }

  /// `POST /api/offers/validate` — previews best automatic offer (when [code]
  /// is null) or validates a specific promo-code offer (when [code] is set).
  Future<OfferValidationResult> validateOffer({
    required List<Map<String, dynamic>> items,
    String? code,
    String? businessId,
  }) async {
    if (_client == null) {
      return const OfferValidationResult(
        applied: false,
        discount: 0,
        reason: 'Offer service unavailable',
      );
    }
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final body = <String, dynamic>{
        'businessId': targetBizId,
        if (code != null && code.trim().isNotEmpty) 'code': code.trim(),
        'items': items,
      };
      final response = await _client.post('/offers/validate', body: body);
      if (response is Map<String, dynamic>) {
        return OfferValidationResult.fromJson(response);
      }
      return const OfferValidationResult(applied: false, discount: 0);
    } on ApiException catch (e) {
      return OfferValidationResult(
        applied: false,
        discount: 0,
        reason: e.message,
      );
    } catch (e) {
      dev.log('Error validating offer: $e', name: 'PromotionRepository');
      return const OfferValidationResult(
        applied: false,
        discount: 0,
        reason: 'Could not validate offer right now.',
      );
    }
  }

  /// `POST /api/coupons/validate` — previews one or more coupon codes against
  /// the cart without reserving a redemption.
  Future<CouponValidationResult> validateCoupons({
    required List<Map<String, dynamic>> items,
    List<String>? codes,
    String? code,
    String? businessId,
  }) async {
    if (_client == null) {
      return const CouponValidationResult(
        applied: false,
        discount: 0,
        reason: 'Coupon service unavailable',
      );
    }
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final body = <String, dynamic>{
        'businessId': targetBizId,
        if (codes != null && codes.isNotEmpty) 'codes': codes,
        if (code != null && code.trim().isNotEmpty) 'code': code.trim(),
        'items': items,
      };
      final response = await _client.post('/coupons/validate', body: body);
      if (response is Map<String, dynamic>) {
        return CouponValidationResult.fromJson(response);
      }
      return const CouponValidationResult(applied: false, discount: 0);
    } on ApiException catch (e) {
      return CouponValidationResult(
        applied: false,
        discount: 0,
        reason: e.message,
      );
    } catch (e) {
      dev.log('Error validating coupons: $e', name: 'PromotionRepository');
      return const CouponValidationResult(
        applied: false,
        discount: 0,
        reason: 'Could not validate coupon right now.',
      );
    }
  }

  Future<PromotionModel?> getActivePromotion() async => null;
}

final promotionRepositoryProvider = Provider<PromotionRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return PromotionRepository(client);
});

final liveOffersProvider = FutureProvider<List<LiveOffer>>((ref) async {
  return ref.read(promotionRepositoryProvider).getLiveOffers();
});

final promoBannersProvider = FutureProvider<List<PromoBanner>>((ref) async {
  return ref.read(promotionRepositoryProvider).getPromoImages();
});

final activePromotionProvider = FutureProvider<PromotionModel?>((ref) async {
  return ref.read(promotionRepositoryProvider).getActivePromotion();
});
