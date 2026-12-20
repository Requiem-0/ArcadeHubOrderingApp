// lib/core/repositories/booking_repository.dart
import 'dart:developer' as dev;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants.dart';
import '../models/booking_request.dart';
import '../network/api_client.dart';
import 'auth_repository.dart';

/// Thrown when a request could not be handed over. The caller shows the
/// venue's number or error message so the customer still has a way through.
class BookingDeliveryException implements Exception {
  final String message;
  const BookingDeliveryException(this.message);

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
}

/// Real API implementation: communicates directly with Rebuzz POS booking endpoints
/// (POST /api/booking, GET /api/booking, PUT /api/booking/:id).
class ApiBookingRepository implements BookingRepository {
  static const String _prefsKey = ApiClient.bookingsCacheKey;

  final ApiClient _client;
  final String? senderName;

  ApiBookingRepository(this._client, {this.senderName});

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

    // Combine people and zone info into note for venue staff visibility
    final noteParts = <String>[];
    if (request.people > 1) {
      noteParts.add('${request.people} people');
    }
    if (request.zoneName.isNotEmpty &&
        !request.serviceName.toLowerCase().contains(request.zoneName.toLowerCase())) {
      noteParts.add(request.zoneName);
    }
    if (request.note != null && request.note!.trim().isNotEmpty) {
      noteParts.add(request.note!.trim());
    }
    final combinedNote = noteParts.join(' · ');

    final body = <String, dynamic>{
      'businessId': AppConstants.businessId,
      'name': request.serviceName,
      'date': dateStr,
      'time': timeStr,
      if (combinedNote.isNotEmpty) 'note': combinedNote,
    };

    dev.log('Submitting booking to /booking: $body', name: 'ApiBookingRepository');

    try {
      final response = await _client.post('/booking', body: body);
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
      throw BookingDeliveryException(e.message);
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
      throw BookingDeliveryException(e.message);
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
      throw BookingDeliveryException(e.message);
    } catch (e) {
      dev.log('Reschedule error: $e', name: 'ApiBookingRepository', error: e);
      throw BookingDeliveryException('Failed to reschedule booking: $e');
    }
  }

  @override
  Future<Set<DateTime>> unavailable({required String zoneId}) async => const {};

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

final myBookingsProvider = FutureProvider<List<BookingRequest>>((ref) async {
  return ref.watch(bookingRepositoryProvider).mine();
});
