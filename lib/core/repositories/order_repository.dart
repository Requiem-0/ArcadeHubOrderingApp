import '../constants.dart';
// lib/core/repositories/order_repository.dart
import 'dart:developer' as dev;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';
import '../../features/orders/data/order_model.dart';

class OrderRepository {
  final ApiClient _client;

  OrderRepository(this._client);

  /// Fetch all tickets/orders
  Future<List<OrderModel>> getTickets({String? businessId}) async {
    try {
      final response = await _client.get('/ticket/');
      final rawList = (response is Map && response['tickets'] is List)
          ? response['tickets'] as List
          : (response is Map && response['data'] is List)
              ? response['data'] as List
              : (response is List ? response : []);

      if (rawList.isEmpty) return [];

      final targetBizId = businessId ?? AppConstants.activeBusinessId;

      final allOrders = rawList
          .whereType<Map<String, dynamic>>()
          .map((t) => OrderModel.fromJson(t))
          .toList();

      final filteredOrders = allOrders.where((order) {
        if (order.businessId == null) return true;
        return order.businessId == targetBizId;
      }).toList();

      return filteredOrders;
    } catch (e) {
      dev.log('Error fetching tickets API: $e', name: 'OrderRepository');
      return [];
    }
  }

  /// Fetch simplified order history for current customer
  Future<List<OrderModel>> getMyOrders({String? businessId}) async {
    try {
      final response = await _client.get('/ticket/my-orders');
      final rawList = (response is Map && response['orders'] is List)
          ? response['orders'] as List
          : (response is Map && response['data'] is List)
              ? response['data'] as List
              : (response is List ? response : []);

      if (rawList.isEmpty) return [];

      final targetBizId = businessId ?? AppConstants.activeBusinessId;

      final allOrders = rawList
          .whereType<Map<String, dynamic>>()
          .map((o) => OrderModel.fromJson(o))
          .toList();

      // Filter by active business ID to prevent cross-tenant data leakage
      final filteredOrders = allOrders.where((order) {
        if (order.businessId == null) return true;
        return order.businessId == targetBizId;
      }).toList();

      return filteredOrders;
    } catch (e) {
      dev.log('Error fetching my-orders API: $e', name: 'OrderRepository');
      return [];
    }
  }

  /// Fetch full ticket details & metadata.
  ///
  /// Throws when the ticket cannot be read. It used to fall back to a sample
  /// order, which put an invented order on screen in place of the customer's
  /// own; the details screen keeps the order it already has instead.
  Future<OrderModel> getTicketById(String id) async {
    final response = await _client.get('/ticket/$id');
    final rawMap = (response is Map && response['ticket'] != null)
        ? response['ticket']
        : (response is Map && response['response'] != null)
            ? response['response']
            : response;
    return OrderModel.fromJson(rawMap as Map<String, dynamic>);
  }

  /// Place the order with `POST /api/ticket`.
  ///
  /// This throws when the server does not take the order, with its reason in
  /// [ApiException.message] (a bad code, the bill already open, and so on).
  /// It must never hand back an order the server did not make: the customer
  /// would believe the kitchen had it.
  ///
  /// There is no dry run here: the endpoint has no such option, and a table
  /// customer's call adds to their open bill, so totals are worked out in the
  /// app and the server's own figures come back on the ticket.
  Future<OrderModel> createTicket({
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double totalAmount,
    String? spot,
    String? paymentMethod,
    String? note,
    String? offerCode,
    List<String>? couponCodes,
  }) async {
    final payload = <String, dynamic>{
      'businessId': AppConstants.activeBusinessId,
      'ticketName': spot != null && spot.isNotEmpty ? 'Table $spot' : 'Online Order',
      'items': items,
      'total': subtotal,
      'grandTotal': totalAmount,
      'paymentMethod': paymentMethod ?? 'cash',
      'paidStatus': 'unpaid',
      if (spot case final s? when s.isNotEmpty) 'table': s,
      if (note case final n? when n.trim().isNotEmpty) 'notes': n.trim(),
      if (offerCode != null && offerCode.isNotEmpty) 'offerCode': offerCode,
      if (couponCodes != null && couponCodes.isNotEmpty)
        'couponCodes': couponCodes,
    };

    final response = await _client.post('/ticket/', body: payload);
    final rawData = (response is Map && response['response'] != null)
        ? response['response']
        : (response is Map && response['ticket'] != null)
            ? response['ticket']
            : (response is Map && response['data'] != null)
                ? response['data']
                : response;

    if (rawData is Map<String, dynamic>) {
      return OrderModel.fromJson(rawData);
    }
    throw ApiException('The order was not confirmed. Please try again.');
  }

  /// Send dine-in table request (water, waiter, food status, bill)
  Future<dynamic> sendTableRequest({
    required String tableOrSpot,
    required String requestType, // 'water', 'waiter', 'food', 'bill'
    String? message,
  }) async {
    return await _client.post('/ticket/table-request', body: <String, dynamic>{
      'businessId': AppConstants.activeBusinessId,
      'table': tableOrSpot,
      'spot': tableOrSpot,
      'requestType': requestType,
      if (message case final m?) 'message': m,
    });
  }
}

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return OrderRepository(client);
});

final myOrdersProvider = FutureProvider<List<OrderModel>>((ref) async {
  return ref.read(orderRepositoryProvider).getMyOrders();
});
