// lib/core/repositories/pos_repository.dart
import 'dart:developer' as dev;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';
import '../constants.dart';
import '../../features/catalogue/data/product_model.dart';

class PosRepository {
  final ApiClient _client;

  PosRepository(this._client);

  /// Fetch the full catalog. Errors propagate rather than falling back to
  /// sample data, so screens hide or show a retry instead of fake products.
  Future<List<ProductModel>> getCatalog({String? businessId}) async {
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final endpoint = '/businesses/$targetBizId/products';
      final response = await _client.get(endpoint);

      final rawList = (response is Map && response['products'] is List)
          ? response['products'] as List
          : (response is List ? response : []);

      final products = rawList
          .map((p) => ProductModel.fromJson(p as Map<String, dynamic>))
          .toList();

      return _withCategoryNames(products, targetBizId);
    } catch (e) {
      dev.log('API catalog fetch error: $e', name: 'PosRepository');
      rethrow;
    }
  }

  /// Products carry their categories as ids; the names ("Drinks") live in a
  /// separate list. Swap ids for names so screens can filter on them.
  Future<List<ProductModel>> _withCategoryNames(
    List<ProductModel> products,
    String businessId,
  ) async {
    final categories = await getCategories(businessId: businessId);
    final names = {for (final c in categories) c.id: c.name};
    return [
      for (final p in products)
        p.withCategories([for (final c in p.allCategories) names[c] ?? c]),
    ];
  }

  /// Fetch product categories
  Future<List<CategoryModel>> getCategories({String? businessId}) async {
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final endpoint = '/businesses/$targetBizId/products/categories';
      final response = await _client.get(endpoint);

      final rawList = (response is Map && response['categories'] is List)
          ? response['categories'] as List
          : (response is List ? response : []);

      return rawList
          .map((c) => CategoryModel.fromJson(c as Map<String, dynamic>))
          .toList();
    } catch (e) {
      dev.log('Error fetching categories: $e', name: 'PosRepository');
      return [];
    }
  }

  /// Fetch products by category ID
  Future<List<ProductModel>> getProductsByCategory(String categoryId, {String? businessId}) async {
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final endpoint = '/businesses/$targetBizId/products/category/$categoryId';
      final response = await _client.get(endpoint);

      final rawList = (response is Map && response['products'] is List)
          ? response['products'] as List
          : (response is List ? response : []);

      return rawList
          .map((p) => ProductModel.fromJson(p as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // No sample food: a customer must never see, or order, an item the POS
      // does not have. The screen shows its error state instead.
      rethrow;
    }
  }

  /// Fetch popular products
  Future<List<ProductModel>> getPopularProducts({String? businessId}) async {
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final endpoint = '/businesses/$targetBizId/products/popularity';
      final response = await _client.get(endpoint);

      final rawList = (response is Map && response['products'] is List)
          ? response['products'] as List
          : (response is List ? response : []);

      return rawList
          .map((p) => ProductModel.fromJson(p as Map<String, dynamic>))
          .toList();
    } catch (_) {
      rethrow;
    }
  }

  /// Fetch single product details
  Future<ProductModel> getProductById(String id, {String? businessId}) async {
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final endpoint = '/businesses/$targetBizId/products/$id';
      final response = await _client.get(endpoint);
      final rawMap = (response is Map && response['product'] != null)
          ? response['product']
          : response;
      final product = ProductModel.fromJson(rawMap as Map<String, dynamic>);
      return (await _withCategoryNames([product], targetBizId)).first;
    } catch (_) {
      // This used to hand back an unrelated product for an unknown id.
      rethrow;
    }
  }

  /// Search products by keyword
  Future<List<ProductModel>> searchProducts(String keyword) async {
    try {
      final response = await _client.get('/products/search/$keyword');
      final rawList = (response is Map && response['products'] is List)
          ? response['products'] as List
          : (response is List ? response : []);

      return rawList
          .map((p) => ProductModel.fromJson(p as Map<String, dynamic>))
          .toList();
    } catch (_) {
      rethrow;
    }
  }

  /// Send product inquiry email
  Future<dynamic> sendInquiryMail(Map<String, dynamic> payload) async {
    return await _client.post('/products/sendMail', body: payload);
  }

  /// Fetch customer recently ordered products
  Future<List<ProductModel>> getRecentPurchases({String? businessId}) async {
    final targetBizId = businessId ?? AppConstants.activeBusinessId;
    try {
      final endpoint = '/businesses/$targetBizId/products/recent-purchase';
      final response = await _client.get(endpoint);
      final rawList = (response is Map && response['products'] is List)
          ? response['products'] as List
          : (response is List ? response : []);

      return rawList
          .map((p) => ProductModel.fromJson(p as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Filter the catalogue for a zone page.
  ///
  /// The Sports Bar serves drinks and the Rooftop Restro serves everything
  /// else, split on the item's POS category: any category with "drink" in its
  /// name (Drinks, Soft Drinks, Hot Drinks...) goes to the bar. Bundles have
  /// their own home section and stay out of both.
  Future<List<ProductModel>> getProductsForZone(String zoneId, {String? businessId}) async {
    final catalog = await getCatalog(businessId: businessId);
    // Bookable items are booked, not ordered, so they are never on a zone's
    // menu; they show in that zone's booking section instead.
    final menu =
        catalog.where((p) => !_isBundle(p) && !p.isBookable).toList();

    switch (zoneId.toLowerCase()) {
      case 'sportsbar':
        return menu.where(_isDrink).toList();
      case 'rooftop':
        return menu.where((p) => !_isDrink(p)).toList();
      default:
        return menu;
    }
  }

  static bool _isDrink(ProductModel p) =>
      p.category.toLowerCase().contains('drink');

  static bool _isBundle(ProductModel p) =>
      p.category.trim().toLowerCase().startsWith('bundle');
}

final posRepositoryProvider = Provider<PosRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return PosRepository(client);
});

final zoneProductsProvider = FutureProvider.family<List<ProductModel>, String>((ref, zoneId) async {
  return ref.read(posRepositoryProvider).getProductsForZone(zoneId);
});

/// What the customer can order: the POS catalogue without the items that are
/// booked instead (a `Book-<Zone>` category, "Bookings", or a bookable tag).
/// Those belong to the Book tab, so no menu, search or favourites list sees
/// them. Bookable services read the catalogue directly, not through this.
final catalogProvider = FutureProvider<List<ProductModel>>((ref) async {
  final all = await ref
      .read(posRepositoryProvider)
      .getCatalog(businessId: AppConstants.activeBusinessId);
  return [
    for (final p in all)
      if (!p.isBookable) p,
  ];
});

final bundleProductsProvider = Provider<AsyncValue<List<ProductModel>>>((ref) {
  final catalogAsync = ref.watch(catalogProvider);
  return catalogAsync.whenData((products) => products
      .where((p) =>
          p.category.trim().toLowerCase() == 'bundle' ||
          p.category.trim().toLowerCase() == 'bundles')
      .toList());
});
