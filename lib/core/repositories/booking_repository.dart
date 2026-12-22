// lib/core/repositories/booking_repository.dart
import 'dart:developer' as dev;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants.dart';
import '../models/booking_availability.dart';
import '../models/booking_request.dart';
import '../network/api_client.dart';
import 'auth_repository.dart';

/// Thrown when a request could not be handed over. The caller shows the
/// venue's number or error message so the customer still has a way through.
class BookingDeliveryException implements Exception {
  final String message;

  /// The backend's error code, such as `SLOT_TAKEN`, when it sent one.
  final String? code;

  const BookingDeliveryException(this.message, {this.code});

  /// Another customer got the time first.
  bool get slotTaken => code == 'SLOT_TAKEN';

  @override
  String toString() => message;
}

/// Abstract contract for booking operations.
abstract class BookingRepository {
  /// Hands the request to the venue and returns the created record.
  Future<BookingRequest> submit(BookingRequest request);

  /// The customer's own bookings, newest first.
  Future<List<BookingRequest>> mine();

  /// Cancels an existing appointment.
  Future<void> cancel(String id);

  /// Reschedules an existing appointment to a new date and time.
  Future<void> reschedule({
    required String id,
    required DateTime day,
    required String time,
    String? note,
  });

  /// Days that are already taken for a zone.
  Future<Set<DateTime>> unavailable({required String zoneId});

  /// Which start times are still free on [day], for a POS product when one is
  /// given. Null when the venue cannot say, so the caller offers every time
  /// and leaves the clash to the server.
  Future<BookingAvailability?> availability({
    required DateTime day,
    String? productId,
  });
}

/// The backend's error as the customer should read it.
BookingDeliveryException _deliveryError(ApiException e) {
  final body = e.body;
  final code = body is Map ? body['code']?.toString() : null;
  if (code == 'SLOT_TAKEN') {
    return BookingDeliveryException(
      'That time was just taken. Please pick another time.',
      code: code,
    );
  }
  return BookingDeliveryException(e.message, code: code);
}

/// Codes that mean the POS product is not set up for booking, so the request
/// can still go through as an ordinary venue booking.
bool _productNotBookable(ApiException e) {
  final body = e.body;
  final code = body is Map ? body['code']?.toString() : null;
  return code == 'NOT_BOOKABLE' || code == 'PRODUCT_NOT_FOUND';
}

/// Real API implementation: communicates directly with Rebuzz POS booking endpoints
/// (POST /api/booking, GET /api/booking, PUT /api/booking/:id).
class ApiBookingRepository implements BookingRepository {
  static const String _prefsKey = ApiClient.bookingsCacheKey;

  final ApiClient _client;
  final String? senderName;
  final DateTime Function() _now;

  ApiBookingRepository(
    this._client, {
    this.senderName,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// The last good availability answer per day and product, kept so a dropped
  /// connection does not change what the time wheel offers. Shared across
  /// instances, since the repository is rebuilt when the signed-in user
  /// changes.
  static final Map<String, ({DateTime at, BookingAvailability value})>
      _lastKnown = {};

  /// Past this age a remembered answer is no better than offering every time.
  static const Duration lastKnownLife = Duration(minutes: 10);

  @visibleForTesting
  static void forgetAvailability() => _lastKnown.clear();

  @override
  Future<BookingRequest> submit(BookingRequest request) async {
    final token = await _client.getToken();
    if (token == null || token.isEmpty) {
      throw const BookingDeliveryException(
        'Please sign in or create an account to book an appointment.',
      );
    }

    // Backend expects 'YYYY-MM-DD'
    final dateStr = DateFormat('yyyy-MM-dd').format(request.day);

    // Backend expects 24-hr 'HH:mm'
    final timeStr = request.time;

    // Combine zone info and the customer's own note for venue staff. The
    // headcount goes in as a number when the booking is tied to a product;
    // the old free-text form is only for bookings the server cannot link.
    String noteFor({required bool withPeople}) {
      final noteParts = <String>[];
      if (withPeople && request.people > 1) {
        noteParts.add('${request.people} people');
      }
      if (request.zoneName.isNotEmpty &&
          !request.serviceName
              .toLowerCase()
              .contains(request.zoneName.toLowerCase())) {
        noteParts.add(request.zoneName);
      }
      if (request.note != null && request.note!.trim().isNotEmpty) {
        noteParts.add(request.note!.trim());
      }
      return noteParts.join(' · ');
    }

    Map<String, dynamic> bodyFor({required bool linked}) {
      final note = noteFor(withPeople: !linked);
      return <String, dynamic>{
        'businessId': AppConstants.businessId,
        'name': request.serviceName,
        'date': dateStr,
        'time': timeStr,
        'people': request.people,
        if (linked) ...{
          'productId': request.productId,
          if (request.variantId != null) 'variantId': request.variantId,
          if (request.addonIds.isNotEmpty) 'addonIds': request.addonIds,
        },
        if (note.isNotEmpty) 'note': note,
      };
    }

    final linked = request.productId != null && request.productId!.isNotEmpty;
    final body = bodyFor(linked: linked);

    try {
      dynamic response;
      try {
        response = await _client.post('/booking', body: body);
      } on ApiException catch (e) {
        // The POS product is not marked bookable: book it as an ordinary
        // venue booking instead of refusing the customer.
        if (!linked || !_productNotBookable(e)) rethrow;
        response = await _client.post('/booking', body: bodyFor(linked: false));
      }
      dev.log('Booking submitted successfully: $response', name: 'ApiBookingRepository');

      BookingRequest created = request;
      if (response is Map && response['data']?['appointment'] is Map) {
        final aptJson = Map<String, dynamic>.from(response['data']['appointment']);
        created = BookingRequest.fromApiJson(aptJson, fallback: request);
      }

      // Cache locally
      await _cacheBooking(created);
      return created;
    } on ApiException catch (e) {
      dev.log('Booking ApiException: ${e.message}', name: 'ApiBookingRepository', error: e);
      throw _deliveryError(e);
    } catch (e) {
      dev.log('Booking Error: $e', name: 'ApiBookingRepository', error: e);
      throw BookingDeliveryException('Failed to submit booking: $e');
    }
  }

  @override
  Future<List<BookingRequest>> mine() async {
    final token = await _client.getToken();
    if (token == null || token.isEmpty) {
      return const [];
    }

    try {
      final response = await _client.get('/booking');
      dev.log('Fetched bookings: $response', name: 'ApiBookingRepository');

      if (response is Map && response['data']?['appointments'] is List) {
        final list = response['data']['appointments'] as List;
        final results = <BookingRequest>[];
        for (final item in list) {
          if (item is Map) {
            final json = Map<String, dynamic>.from(item);
            final parsed = BookingRequest.fromApiJson(json);
            results.add(parsed);
          }
        }
        results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        await _saveLocalCache(results);
        return results;
      }
      return await _loadLocalCache();
    } catch (e) {
      dev.log('Error fetching bookings from API: $e. Falling back to cache.',
          name: 'ApiBookingRepository', error: e);
      return await _loadLocalCache();
    }
  }

  @override
  Future<void> cancel(String id) async {
    try {
      dev.log('Cancelling booking $id', name: 'ApiBookingRepository');
      await _client.put('/booking/$id', body: {
        'status': 'canceled',
      });
      final cached = await _loadLocalCache();
      final updated = [
        for (final r in cached)
          r.id == id ? r.copyWith(status: BookingStatus.cancelled, rawStatus: 'canceled') : r,
      ];
      await _saveLocalCache(updated);
    } on ApiException catch (e) {
      dev.log('Cancel ApiException: ${e.message}', name: 'ApiBookingRepository', error: e);
      throw _deliveryError(e);
    } catch (e) {
      dev.log('Cancel error: $e', name: 'ApiBookingRepository', error: e);
      throw BookingDeliveryException('Failed to cancel booking: $e');
    }
  }

  @override
  Future<void> reschedule({
    required String id,
    required DateTime day,
    required String time,
    String? note,
  }) async {
    final dateStr = DateFormat('yyyy-MM-dd').format(day);
    try {
      dev.log('Rescheduling booking $id to $dateStr at $time', name: 'ApiBookingRepository');
      await _client.put('/booking/$id', body: {
        'date': dateStr,
        'time': time,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final cached = await _loadLocalCache();
      final updated = [
        for (final r in cached)
          r.id == id ? r.copyWith(day: day, time: time, note: note ?? r.note) : r,
      ];
      await _saveLocalCache(updated);
    } on ApiException catch (e) {
      dev.log('Reschedule ApiException: ${e.message}', name: 'ApiBookingRepository', error: e);
      throw _deliveryError(e);
    } catch (e) {
      dev.log('Reschedule error: $e', name: 'ApiBookingRepository', error: e);
      throw BookingDeliveryException('Failed to reschedule booking: $e');
    }
  }

  @override
  Future<Set<DateTime>> unavailable({required String zoneId}) async => const {};

  @override
  Future<BookingAvailability?> availability({
    required DateTime day,
    String? productId,
  }) async {
    final date = DateFormat('yyyy-MM-dd').format(day);
    Future<BookingAvailability?> fetch(String? product) async {
      final response = await _client.get(
        '/booking/availability',
        queryParams: {
          'businessId': AppConstants.businessId,
          'date': date,
          if (product != null && product.isNotEmpty) 'productId': product,
        },
      );
      final data = response is Map ? response['data'] : null;
      return data is Map
          ? BookingAvailability.fromJson(Map<String, dynamic>.from(data))
          : null;
    }

    final key = '$date|${productId ?? ''}';
    try {
      BookingAvailability? found;
      try {
        found = await fetch(productId);
      } on ApiException catch (e) {
        if (productId == null || !_productNotBookable(e)) rethrow;
        found = await fetch(null);
      }
      if (found != null) _lastKnown[key] = (at: _now(), value: found);
      return found;
    } catch (e) {
      // Availability is a convenience, so it falls back in two steps: the
      // last answer for this day if it is recent, and otherwise nothing, which
      // offers every time in opening hours. The server still refuses a clash.
      dev.log('Availability unavailable: $e', name: 'ApiBookingRepository');
      final known = _lastKnown[key];
      if (known != null && _now().difference(known.at) <= lastKnownLife) {
        return known.value;
      }
      return null;
    }
  }

  Future<void> _cacheBooking(BookingRequest item) async {
    final current = await _loadLocalCache();
    final updated = [item, ...current.where((r) => r.id != item.id)];
    await _saveLocalCache(updated);
  }

  Future<List<BookingRequest>> _loadLocalCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_prefsKey) ?? const [];
      final found = <BookingRequest>[];
      for (final line in raw) {
        final parsed = BookingRequest.decode(line);
        if (parsed != null) found.add(parsed);
      }
      found.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return found;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveLocalCache(List<BookingRequest> requests) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefsKey,
        [for (final r in requests) r.encode()],
      );
    } catch (_) {}
  }
}

/// Sends the request to the venue's WhatsApp as an alternate/fallback concierge.
class WhatsAppBookingRepository implements BookingRepository {
  static const String _prefsKey = 'arcade_hub_booking_requests';

  final Future<bool> Function(Uri uri) launcher;
  final String? senderName;

  WhatsAppBookingRepository({
    Future<bool> Function(Uri uri)? launcher,
    this.senderName,
  }) : launcher = launcher ??
            ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  @override
  Future<BookingRequest> submit(BookingRequest request) async {
    final opened = await launcher(whatsappUriFor(request, name: senderName));
    if (!opened) {
      throw BookingDeliveryException(
        'Could not open WhatsApp. Call ${AppConstants.bookingWhatsappFormatted}.',
      );
    }
    final all = await mine();
    await _write([request, ...all]);
    return request;
  }

  @override
  Future<List<BookingRequest>> mine() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_prefsKey) ?? const [];
      final found = <BookingRequest>[];
      for (final line in raw) {
        final parsed = BookingRequest.decode(line);
        if (parsed != null) found.add(parsed);
      }
      found.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return found;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> cancel(String id) async {
    final all = await mine();
    await _write([
      for (final r in all)
        r.id == id ? r.copyWith(status: BookingStatus.cancelled) : r,
    ]);
  }

  @override
  Future<void> reschedule({
    required String id,
    required DateTime day,
    required String time,
    String? note,
  }) async {
    final all = await mine();
    await _write([
      for (final r in all)
        r.id == id ? r.copyWith(day: day, time: time, note: note ?? r.note) : r,
    ]);
  }

  @override
  Future<Set<DateTime>> unavailable({required String zoneId}) async => const {};

  @override
  Future<BookingAvailability?> availability({
    required DateTime day,
    String? productId,
  }) async => null;

  Future<void> _write(List<BookingRequest> requests) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _prefsKey,
        [for (final r in requests) r.encode()],
      );
    } catch (_) {}
  }
}

/// The WhatsApp link that carries a booking request.
Uri whatsappUriFor(BookingRequest r, {String? name}) {
  final hasName = name != null && name.trim().isNotEmpty;
  final lines = [
    'Booking request',
    '',
    '${r.serviceName}${r.zoneName.isNotEmpty ? ' - ${r.zoneName}' : ''}',
    '${DateFormat('EEE d MMM').format(r.day)}, ${r.displayTime}',
    '${r.people} ${r.people == 1 ? 'person' : 'people'}',
    if (r.price != null) 'Listed at ${AppConstants.formatPrice(r.price!)}',
    if (r.note != null) 'Note: ${r.note}',
    if (hasName) '',
    if (hasName) name.trim(),
  ];
  final digits = AppConstants.bookingWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
  return Uri.parse(
    'https://wa.me/$digits?text=${Uri.encodeComponent(lines.join('\n'))}',
  );
}

/// The active booking repository connected to the POS API endpoints.
final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  final name = ref.watch(currentUserProvider).valueOrNull?.name;
  return ApiBookingRepository(client, senderName: name);
});

/// Which times are free on a day, for one product or the venue as a whole.
/// Null while unknown or when it cannot be fetched.
typedef AvailabilityKey = ({DateTime day, String? productId});

final bookingAvailabilityProvider = FutureProvider.autoDispose
    .family<BookingAvailability?, AvailabilityKey>((ref, key) {
  return ref
      .watch(bookingRepositoryProvider)
      .availability(day: key.day, productId: key.productId);
});

final myBookingsProvider = FutureProvider<List<BookingRequest>>((ref) async {
  return ref.watch(bookingRepositoryProvider).mine();
});
