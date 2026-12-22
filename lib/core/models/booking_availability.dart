// lib/core/models/booking_availability.dart

/// Which times the venue can still take on one day, as the backend reports
/// them (`GET /booking/availability`). Nothing about other customers is in it,
/// only whether a start time is free.
class BookingAvailability {
  /// The day, as the venue's calendar date (YYYY-MM-DD).
  final String date;

  /// How many bookings can share a time.
  final int capacity;

  /// How long one booking holds its slot.
  final int durationMinutes;

  /// Each offered start time (24-hour "HH:mm") and how many places it has
  /// left. A time that is not listed is not offered: closed, or already past.
  final Map<String, int> remaining;

  const BookingAvailability({
    required this.date,
    required this.capacity,
    required this.durationMinutes,
    required this.remaining,
  });

  /// Whether the venue offers [hhmm] as a start time at all. A time it
  /// lists as taken is offered but not free; one it leaves out (closed, past,
  /// or too late to finish before closing) is not offered.
  bool offers(String hhmm) => remaining.containsKey(hhmm);

  /// Whether a booking can start at [hhmm] ("HH:mm").
  bool isFree(String hhmm) => (remaining[hhmm] ?? 0) > 0;

  /// Whether the day has no free start time at all.
  bool get isFull => !remaining.values.any((n) => n > 0);

  /// Parses the `data` object of an availability response.
  factory BookingAvailability.fromJson(Map<String, dynamic> json) {
    final remaining = <String, int>{};
    final slots = json['slots'];
    if (slots is List) {
      for (final s in slots) {
        if (s is! Map) continue;
        final time = s['time']?.toString();
        if (time == null) continue;
        final left = int.tryParse(s['remaining']?.toString() ?? '');
        remaining[time] = s['available'] == true ? (left ?? 1).clamp(1, 1 << 20) : 0;
      }
    }
    return BookingAvailability(
      date: json['date']?.toString() ?? '',
      capacity: int.tryParse(json['capacity']?.toString() ?? '') ?? 1,
      durationMinutes:
          int.tryParse(json['durationMinutes']?.toString() ?? '') ?? 60,
      remaining: remaining,
    );
  }
}
