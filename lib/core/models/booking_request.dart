// lib/core/models/booking_request.dart
import 'dart:convert';
import '../constants.dart';

/// Status of an appointment. Maps directly to the Rebuzz POS appointment statuses.
enum BookingStatus {
  requested,
  confirmed,
  completed,
  declined,
  cancelled,
  noShow,
}

/// One booking a customer has asked for: which service, when, for how many.
class BookingRequest {
  final String id;
  final String serviceId;
  final String serviceName;
  final String zoneId;
  final String zoneName;

  /// The day, with no time on it.
  final DateTime day;

  /// The arrival time (stored as 24-hr "HH:mm" matching the Rebuzz POS API).
  final String time;

  final int people;
  final String? note;
  final double? price;
  final BookingStatus status;
  final String? rawStatus;
  final DateTime createdAt;

  // Additional staff and customer metadata from the POS
  final String? employeeName;
  final String? employeePhone;
  final String? employeeEmail;
  final String? customerName;
  final String? customerPhone;

  // What the backend needs to hold the right slot and price it itself. Only
  // sent with a new booking; the server returns them, the local cache does not
  // keep them.
  final String? productId;
  final String? variantId;
  final List<String> addonIds;

  const BookingRequest({
    required this.id,
    required this.serviceId,
    required this.serviceName,
    required this.zoneId,
    required this.zoneName,
    required this.day,
    required this.time,
    required this.people,
    required this.createdAt,
    this.note,
    this.price,
    this.status = BookingStatus.requested,
    this.rawStatus,
    this.employeeName,
    this.employeePhone,
    this.employeeEmail,
    this.customerName,
    this.customerPhone,
    this.productId,
    this.variantId,
    this.addonIds = const [],
  });

  /// Formatted friendly 12-hour time for display (e.g. "18:30" -> "6:30 PM").
  String get displayTime {
    if (time.toUpperCase().contains('AM') || time.toUpperCase().contains('PM')) {
      return time;
    }
    if (time.contains(':')) {
      final parts = time.split(':');
      final hour = int.tryParse(parts[0].trim());
      final minPart = parts[1].trim().split(' ').first;
      final minute = int.tryParse(minPart);
      if (hour != null && minute != null) {
        final period = hour >= 12 ? 'PM' : 'AM';
        final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
        return '$displayHour:${minute.toString().padLeft(2, '0')} $period';
      }
    }
    return time;
  }

  /// Still ahead of the customer, so it can be moved or cancelled.
  bool get isOpen =>
      status == BookingStatus.requested || status == BookingStatus.confirmed;

  /// Whether this is an open booking for exactly that day and time.
  bool isOpenAt(DateTime onDay, String atTime) =>
      isOpen &&
      day.year == onDay.year &&
      day.month == onDay.month &&
      day.day == onDay.day &&
      time == atTime;

  /// The note to send when rescheduling with a reason. The booking details
  /// already in the note are kept, and an earlier reason is replaced. Null
  /// when there is no reason, so the note is left alone.
  static String? noteWithRescheduleReason(String? note, String reason) {
    if (reason.trim().isEmpty) return null;
    const prefix = 'Rescheduled: ';
    return [
      for (final part in (note ?? '').split(' · '))
        if (part.isNotEmpty && !part.startsWith(prefix)) part,
      '$prefix${reason.trim()}',
    ].join(' · ');
  }

  /// The server fills in "No Note" when a booking has none.
  static String? _cleanNote(String? raw) {
    final text = raw?.trim() ?? '';
    return text.isEmpty || text.toLowerCase() == 'no note' ? null : text;
  }

  /// A new request created before sending to the backend.
  factory BookingRequest.create({
    required String serviceId,
    required String serviceName,
    required String zoneId,
    required String zoneName,
    required DateTime day,
    required String time,
    required int people,
    String? note,
    double? price,
    String? productId,
    String? variantId,
    List<String> addonIds = const [],
  }) {
    final now = DateTime.now();
    return BookingRequest(
      id: 'bk-${now.microsecondsSinceEpoch}',
      serviceId: serviceId,
      serviceName: serviceName,
      zoneId: zoneId,
      zoneName: zoneName,
      day: DateTime(day.year, day.month, day.day),
      time: time,
      people: people,
      note: (note == null || note.trim().isEmpty) ? null : note.trim(),
      price: price,
      status: BookingStatus.requested,
      rawStatus: 'pending',
      createdAt: now,
      productId: productId,
      variantId: variantId,
      addonIds: addonIds,
    );
  }

  BookingRequest copyWith({
    String? id,
    String? serviceId,
    String? serviceName,
    String? zoneId,
    String? zoneName,
    DateTime? day,
    String? time,
    int? people,
    String? note,
    double? price,
    BookingStatus? status,
    String? rawStatus,
    DateTime? createdAt,
    String? employeeName,
    String? employeePhone,
    String? employeeEmail,
    String? customerName,
    String? customerPhone,
    String? productId,
    String? variantId,
    List<String>? addonIds,
  }) =>
      BookingRequest(
        id: id ?? this.id,
        serviceId: serviceId ?? this.serviceId,
        serviceName: serviceName ?? this.serviceName,
        zoneId: zoneId ?? this.zoneId,
        zoneName: zoneName ?? this.zoneName,
        day: day ?? this.day,
        time: time ?? this.time,
        people: people ?? this.people,
        note: note ?? this.note,
        price: price ?? this.price,
        status: status ?? this.status,
        rawStatus: rawStatus ?? this.rawStatus,
        createdAt: createdAt ?? this.createdAt,
        employeeName: employeeName ?? this.employeeName,
        employeePhone: employeePhone ?? this.employeePhone,
        employeeEmail: employeeEmail ?? this.employeeEmail,
        customerName: customerName ?? this.customerName,
        customerPhone: customerPhone ?? this.customerPhone,
        productId: productId ?? this.productId,
        variantId: variantId ?? this.variantId,
        addonIds: addonIds ?? this.addonIds,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'serviceId': serviceId,
        'serviceName': serviceName,
        'zoneId': zoneId,
        'zoneName': zoneName,
        'day': day.toIso8601String(),
        'time': time,
        'people': people,
        if (note != null) 'note': note,
        if (price != null) 'price': price,
        'status': status.name,
        if (rawStatus != null) 'rawStatus': rawStatus,
        'createdAt': createdAt.toIso8601String(),
        if (employeeName != null) 'employeeName': employeeName,
        if (employeePhone != null) 'employeePhone': employeePhone,
        if (customerName != null) 'customerName': customerName,
        if (customerPhone != null) 'customerPhone': customerPhone,
      };

  /// Parses status strings from the Rebuzz POS API or local storage.
  static BookingStatus parseStatus(String? raw) {
    if (raw == null) return BookingStatus.requested;
    final s = raw.toLowerCase().replaceAll('-', '').replaceAll('_', '').trim();
    if (s == 'pending' || s == 'requested') return BookingStatus.requested;
    if (s == 'confirmed') return BookingStatus.confirmed;
    if (s == 'completed') return BookingStatus.completed;
    if (s == 'canceled' || s == 'cancelled') return BookingStatus.cancelled;
    if (s == 'declined' || s == 'rejected') return BookingStatus.declined;
    if (s == 'noshow') return BookingStatus.noShow;
    return BookingStatus.requested;
  }

  /// Parses an appointment JSON object from the Rebuzz POS API:
  /// e.g. GET /api/booking or POST /api/booking response.
  factory BookingRequest.fromApiJson(
    Map<String, dynamic> json, {
    BookingRequest? fallback,
  }) {
    final id = json['_id']?.toString() ?? json['id']?.toString() ?? fallback?.id ?? '';
    final name = json['name']?.toString() ?? json['serviceName']?.toString() ?? fallback?.serviceName ?? 'Booking';

    // Parse date
    DateTime parsedDay;
    final dateStr = json['date']?.toString() ?? json['from']?.toString() ?? json['day']?.toString();
    if (dateStr != null && dateStr.isNotEmpty) {
      final parsed = DateTime.tryParse(dateStr);
      parsedDay = parsed != null ? DateTime(parsed.year, parsed.month, parsed.day) : (fallback?.day ?? DateTime.now());
    } else {
      parsedDay = fallback?.day ?? DateTime.now();
    }

    final time = json['time']?.toString() ?? fallback?.time ?? '';
    final rawStatus = json['status']?.toString();
    final status = parseStatus(rawStatus ?? fallback?.status.name);

    final note = _cleanNote(json['note']?.toString() ?? fallback?.note);

    // Deduce people count
    int people = fallback?.people ?? 1;
    if (json['people'] != null) {
      people = int.tryParse(json['people'].toString()) ?? people;
    } else if (note != null) {
      final match = RegExp(r'(\d+)\s*(?:people|person|players|guests)', caseSensitive: false).firstMatch(note);
      if (match != null) {
        people = int.tryParse(match.group(1) ?? '') ?? people;
      }
    }

    // Infer zone from serviceName or fallback
    final (zoneId, zoneName) = _inferZone(
      name,
      json['zoneId']?.toString() ?? fallback?.zoneId,
      json['zoneName']?.toString() ?? fallback?.zoneName,
    );

    DateTime createdAt = fallback?.createdAt ?? DateTime.now();
    if (json['createdAt'] != null) {
      createdAt = DateTime.tryParse(json['createdAt'].toString()) ?? createdAt;
    }

    return BookingRequest(
      id: id,
      serviceId: json['serviceId']?.toString() ?? fallback?.serviceId ?? '',
      serviceName: name,
      zoneId: zoneId,
      zoneName: zoneName,
      day: parsedDay,
      time: time,
      people: people,
      note: note,
      price: double.tryParse(json['price']?.toString() ?? '') ?? fallback?.price,
      status: status,
      rawStatus: rawStatus,
      createdAt: createdAt,
      employeeName: json['employeeName']?.toString() ?? fallback?.employeeName,
      employeePhone: json['employeePhone']?.toString() ?? fallback?.employeePhone,
      employeeEmail: json['employeeEmail']?.toString() ?? fallback?.employeeEmail,
      customerName: json['customerName']?.toString() ?? fallback?.customerName,
      customerPhone: json['customerPhone']?.toString() ?? fallback?.customerPhone,
      productId: json['productId']?.toString() ?? fallback?.productId,
      variantId: json['variantId']?.toString() ?? fallback?.variantId,
      addonIds: json['addonIds'] is List
          ? [for (final a in json['addonIds'] as List) a.toString()]
          : (fallback?.addonIds ?? const []),
    );
  }

  static (String, String) _inferZone(
    String serviceName,
    String? explicitZoneId,
    String? explicitZoneName,
  ) {
    if (explicitZoneId != null && explicitZoneId.isNotEmpty) {
      return (explicitZoneId, explicitZoneName ?? '');
    }
    if (!AppConstants.groupBookingsByZone) return ('', '');
    final lower = serviceName.toLowerCase();
    if (lower.contains('area 51') || lower.contains('area51')) return ('area51', 'Area 51');
    if (lower.contains('party')) return ('partyroom', 'Party Room');
    if (lower.contains('vr')) return ('playroom', 'Playroom');
    if (lower.contains('sports') || lower.contains('bar')) return ('sportsbar', 'Sports Bar');
    if (lower.contains('rooftop')) return ('rooftop', 'Rooftop Restro');
    if (lower.contains('easy')) return ('easyroom', 'Easy Room');
    if (lower.contains('ps5')) return ('playroom', 'Playroom');
    return ('', '');
  }

  /// Tolerant decoder for locally stored JSON caches.
  static BookingRequest? tryFromJson(Map<String, dynamic> json) {
    final id = json['id'] ?? json['_id'];
    final day = DateTime.tryParse(json['day']?.toString() ?? json['date']?.toString() ?? '');
    if (id == null || day == null) return null;
    return BookingRequest(
      id: id.toString(),
      serviceId: json['serviceId']?.toString() ?? '',
      serviceName: json['serviceName']?.toString() ?? json['name']?.toString() ?? 'Booking',
      zoneId: json['zoneId']?.toString() ?? '',
      zoneName: json['zoneName']?.toString() ?? '',
      day: day,
      time: json['time']?.toString() ?? '',
      people: int.tryParse(json['people']?.toString() ?? '') ?? 1,
      note: _cleanNote(json['note']?.toString()),
      price: double.tryParse(json['price']?.toString() ?? ''),
      status: parseStatus(json['status']?.toString()),
      rawStatus: json['rawStatus']?.toString() ?? json['status']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? day,
      employeeName: json['employeeName']?.toString(),
      employeePhone: json['employeePhone']?.toString(),
      employeeEmail: json['employeeEmail']?.toString(),
      customerName: json['customerName']?.toString(),
      customerPhone: json['customerPhone']?.toString(),
    );
  }

  String encode() => jsonEncode(toJson());

  static BookingRequest? decode(String raw) {
    try {
      final json = jsonDecode(raw);
      return json is Map<String, dynamic> ? tryFromJson(json) : null;
    } catch (_) {
      return null;
    }
  }
}
