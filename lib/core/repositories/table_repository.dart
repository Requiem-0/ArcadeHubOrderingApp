// lib/core/repositories/table_repository.dart
import 'dart:developer' as dev;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../models/table_session.dart';
import '../network/api_client.dart';
import 'auth_repository.dart';
import 'order_repository.dart';

/// Why a scan did not seat the customer, in words for them.
class TableScanException implements Exception {
  final String message;
  const TableScanException(this.message);

  @override
  String toString() => message;
}

/// The table the customer is at: scanned, remembered, and cleared when they
/// leave. Scanning never replaces a signed-in customer's own account; a guest
/// with no account takes the table's session so they can order from it.
class TableSessionController extends StateNotifier<TableSession?> {
  static const _prefsKey = 'arcade_hub_table_session';

  final ApiClient _client;
  final OrderRepository _orders;

  TableSessionController(this._client, this._orders) : super(null) {
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = TableSession.decode(prefs.getString(_prefsKey));
      if (saved == null || !mounted) return;
      if (saved.isExpired()) {
        await _end(saved);
        return;
      }
      state = saved;
    } catch (_) {}
  }

  /// Seats the customer from a scanned code. Throws [TableScanException] with
  /// a message fit to show.
  Future<TableSession> scan(String raw) async {
    final qr = TableQr.parse(raw);
    if (qr == null) {
      throw const TableScanException(
        'That QR code is not one of our tables. Scan the code on the table.',
      );
    }
    final businessId = qr.businessId ?? AppConstants.activeBusinessId;
    if (businessId != AppConstants.activeBusinessId) {
      throw const TableScanException('That table belongs to another venue.');
    }

    dynamic response;
    try {
      response = await _client.post('/auth/qr-login', body: {
        'businessId': businessId,
        if (qr.tableId != null) 'tableId': qr.tableId,
        if (qr.name != null) 'name': qr.name,
      });
    } on ApiException catch (e) {
      dev.log('qr-login failed: ${e.message}', name: 'TableSession');
      throw TableScanException(
        e.statusCode == 404
            ? 'We could not find that table. Ask a member of staff.'
            : 'Could not connect to the table: ${e.message}',
      );
    } catch (e) {
      throw const TableScanException(
        'Could not reach the venue. Check your connection and try again.',
      );
    }

    // A guest takes the table's session; a signed-in customer keeps theirs.
    final existing = await _client.getToken();
    var ownsToken = false;
    if (existing == null || existing.isEmpty) {
      final token = AuthRepository.tokenFrom(response);
      if (token != null && token.isNotEmpty) {
        await _client.setToken(token);
        ownsToken = true;
      }
    }

    final session = TableSession(
      businessId: businessId,
      tableId: qr.tableId ?? '',
      name: qr.name ?? _nameFrom(response) ?? 'Table',
      expiresAt: response is Map
          ? DateTime.tryParse(response['expiresAt']?.toString() ?? '')
          : null,
      ownsToken: ownsToken,
    );
    state = session;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, session.encode());
    } catch (_) {}
    return session;
  }

  /// The table's name in a login response, wherever the backend puts it.
  static String? _nameFrom(dynamic response) {
    if (response is Map && response['role'] == 'table_user') {
      final n = response['customerName'];
      if (n is String && n.trim().isNotEmpty) return n.trim();
    }
    String? find(dynamic node, int depth) {
      if (node is! Map || depth > 3) return null;
      for (final key in const ['tableName', 'table_name']) {
        final v = node[key];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      final table = node['table'];
      if (table is String && table.trim().isNotEmpty) return table.trim();
      if (table is Map) {
        final n = table['name'] ?? table['label'] ?? table['tableName'];
        if (n is String && n.trim().isNotEmpty) return n.trim();
      }
      for (final v in node.values) {
        final found = find(v, depth + 1);
        if (found != null) return found;
      }
      return null;
    }

    return find(response, 0);
  }

  /// Ends a table session, taking the login with it when the table supplied
  /// it, so an expired guest token is not left behind as a "login".
  Future<void> _end(TableSession table) async {
    if (table.ownsToken) await _client.clearToken();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
    if (mounted && state == table) state = null;
  }

  /// Asks staff for something at the table: water, waiter, or the bill.
  Future<void> request(String type) async {
    final table = state;
    if (table == null) {
      throw const TableScanException('Scan your table first.');
    }
    if (table.isExpired()) {
      await _end(table);
      throw const TableScanException(
        'Your table session has ended. Scan the QR on the table again.',
      );
    }
    try {
      await _orders.sendTableRequest(
        tableOrSpot: table.name,
        requestType: type,
      );
    } on ApiException catch (e) {
      throw TableScanException(
        e.statusCode == 401
            ? 'Your table session has ended. Scan the QR on the table again.'
            : e.message,
      );
    }
  }

  Future<void> leave() async {
    final table = state;
    state = null;
    if (table != null) {
      await _end(table);
    } else {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_prefsKey);
      } catch (_) {}
    }
  }
}

final tableSessionProvider =
    StateNotifierProvider<TableSessionController, TableSession?>((ref) {
  return TableSessionController(
    ref.watch(apiClientProvider),
    ref.watch(orderRepositoryProvider),
  );
});
