// lib/features/services/widgets/slot_picker.dart
// Date and time picking, shared by the booking form and rescheduling.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/brandkit/app_theme_colors.dart';
import '../../../core/constants.dart';
import '../../../core/models/booking_availability.dart';
import '../../../core/utils/app_toast.dart';

/// How far ahead the calendar will page. Bookings further out than this
/// are a phone call.
const int bookingWeeksAhead = 8;

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// A strip of date cards that scrolls sideways, today first, the way a film
/// or show picker lays out its days. Days already gone are not on it.
class BookingDateStrip extends StatefulWidget {
  final DateTime? selected;
  final Color accent;
  final int weeksAhead;
  final ValueChanged<DateTime> onPick;

  const BookingDateStrip({
    super.key,
    required this.selected,
    required this.accent,
    this.weeksAhead = bookingWeeksAhead,
    required this.onPick,
  });

  @override
  State<BookingDateStrip> createState() => _BookingDateStripState();
}

class _BookingDateStripState extends State<BookingDateStrip> {
  static const double _cardWidth = 62;
  static const double _gap = 10;

  final _controller = ScrollController();

  DateTime get _today => _dayOnly(DateTime.now());
  int get _count => widget.weeksAhead * 7 + 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void didUpdateWidget(BookingDateStrip old) {
    super.didUpdateWidget(old);
    final was = old.selected, now = widget.selected;
    if (now != null && (was == null || !_sameDay(was, now))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Brings the chosen card into view, without moving when it already is.
  void _reveal() {
    final chosen = widget.selected;
    if (chosen == null || !mounted || !_controller.hasClients) return;
    final index = _dayOnly(chosen).difference(_today).inDays;
    if (index < 0 || index >= _count) return;
    final left = index * (_cardWidth + _gap);
    final pos = _controller.position;
    final visibleFrom = pos.pixels;
    final visibleTo = pos.pixels + pos.viewportDimension;
    if (left >= visibleFrom && left + _cardWidth <= visibleTo) return;
    _controller.animateTo(
      (left - 16).clamp(0.0, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = _today;
    return SizedBox(
      key: const Key('booking-date-strip'),
      height: 96,
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: _count,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, i) {
          final day = today.add(Duration(days: i));
          return _DateCard(
            day: day,
            width: _cardWidth,
            isToday: i == 0,
            selected:
                widget.selected != null && _sameDay(widget.selected!, day),
            accent: widget.accent,
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onPick(day);
            },
          );
        },
      ),
    );
  }
}

/// Weekday over a big date over the month. Filled when chosen.
class _DateCard extends StatelessWidget {
  final DateTime day;
  final double width;
  final bool isToday;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _DateCard({
    required this.day,
    required this.width,
    required this.isToday,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ink = accent.computeLuminance() > 0.45
        ? const Color(0xFF0A0A0A)
        : Colors.white;
    final main = selected ? ink : colors.textPrimary;
    final soft = selected ? ink.withValues(alpha: 0.75) : colors.textMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: DateFormat('EEEE d MMMM').format(day),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: width,
          decoration: BoxDecoration(
            color: selected ? accent : colors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? accent
                  : isToday
                  ? accent.withValues(alpha: 0.6)
                  : colors.border,
              width: isToday && !selected ? 1.4 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                isToday ? 'TODAY' : DateFormat('E').format(day).toUpperCase(),
                style: GoogleFonts.dmSans(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: soft,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${day.day}',
                style: GoogleFonts.outfit(
                  fontSize: 24,
                  height: 1.05,
                  fontWeight: FontWeight.w900,
                  color: main,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                DateFormat('MMM').format(day).toUpperCase(),
                style: GoogleFonts.dmSans(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: soft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

int _minutesOf(TimeOfDay t) => t.hour * 60 + t.minute;

int get _openMinute => AppConstants.bookingOpenHour * 60;
int get _lastMinute => AppConstants.bookingLastHour * 60;

/// Every time the venue offers, from open to close.
List<TimeOfDay> openingSlots() => [
  for (
    var m = _openMinute;
    m <= _lastMinute;
    m += AppConstants.bookingSlotMinutes
  )
    TimeOfDay(hour: m ~/ 60, minute: m % 60),
];

/// Whether a time is inside opening hours at all, whatever the day.
bool timeIsWithinHours(TimeOfDay time) {
  final m = _minutesOf(time);
  return m >= _openMinute && m <= _lastMinute;
}

/// Whether a time can still be asked for: inside opening hours, and not
/// already behind us if the day is today.
bool slotIsBookable(TimeOfDay slot, DateTime day, {DateTime? now}) {
  if (!timeIsWithinHours(slot)) return false;
  final clock = now ?? DateTime.now();
  if (!_sameDay(day, clock)) return true;
  return _minutesOf(slot) > _minutesOf(TimeOfDay.fromDateTime(clock));
}

/// "3 PM": the hour, with its meridiem, so the minutes need none.
String _hourLabel(int hour) =>
    '${hour % 12 == 0 ? 12 : hour % 12} ${hour < 12 ? 'AM' : 'PM'}';

/// "3:35": the minutes inside an hour already named on its chip.
String _minuteLabel(TimeOfDay t) =>
    '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')}';

String _hhmm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Why some times are greyed out, in plain words.
String _whyGreyedOut(BookingAvailability? a) {
  final minutes = a?.durationMinutes ?? 0;
  final hold = minutes <= 0
      ? 'a while'
      : minutes % 60 == 0
      ? '${minutes ~/ 60} ${minutes == 60 ? 'hour' : 'hours'}'
      : '$minutes min';
  return 'Grey times are already booked. A booking holds the room for $hold, '
      'so the times around it are taken too.';
}

/// One start time on offer, and whether anyone has it already.
class _Slot {
  final TimeOfDay time;
  final bool free;
  const _Slot(this.time, this.free);
}

/// Pick the hour, then the minute. Every time the venue offers is shown, and
/// the ones already taken stay on screen, greyed out, so it is clear they
/// exist and are gone rather than missing. Times that have passed today, or
/// that the venue could not take at all, are not shown.
class BookingTimePicker extends StatefulWidget {
  final DateTime? day;
  final TimeOfDay? selected;
  final Color accent;
  final ValueChanged<TimeOfDay> onPick;

  /// What the venue says is still free on [day]. Null while that is not known
  /// (loading, or the venue cannot say), when every time in opening hours is
  /// offered and the server settles any clash.
  final BookingAvailability? availability;

  const BookingTimePicker({
    super.key,
    required this.day,
    required this.selected,
    required this.accent,
    required this.onPick,
    this.availability,
  });

  @override
  State<BookingTimePicker> createState() => _BookingTimePickerState();
}

class _BookingTimePickerState extends State<BookingTimePicker> {
  @override
  void initState() {
    super.initState();
    // Land on a real, free time straight away, so choosing one is a
    // correction rather than another step.
    WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
  }

  @override
  void didUpdateWidget(BookingTimePicker old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day ||
        old.selected != widget.selected ||
        old.availability != widget.availability) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
    }
  }

  /// Every time still worth showing on the chosen day, free or taken.
  List<_Slot> get _slots {
    final day = widget.day;
    if (day == null) return const [];
    final a = widget.availability;
    return [
      for (final t in openingSlots())
        if (slotIsBookable(t, day) && (a == null || a.offers(_hhmm(t))))
          _Slot(t, a == null || a.isFree(_hhmm(t))),
    ];
  }

  List<_Slot> get _freeSlots => [
    for (final s in _slots)
      if (s.free) s,
  ];

  /// The time being shown as chosen: the picked one while it is still free,
  /// otherwise the first free time left.
  TimeOfDay? get _showing {
    final free = _freeSlots;
    if (free.isEmpty) return null;
    final chosen = widget.selected;
    if (chosen != null && free.any((s) => _isSameTime(s.time, chosen))) {
      return chosen;
    }
    return free.first.time;
  }

  /// Keeps the picker, and the booking, on the same time.
  void _settle() {
    final showing = _showing;
    if (showing == null || !mounted) return;
    if (widget.selected == null || !_isSameTime(widget.selected!, showing)) {
      widget.onPick(showing);
    }
  }

  void _pickHour(int hour) {
    final free = [
      for (final s in _freeSlots)
        if (s.time.hour == hour) s.time,
    ];
    if (free.isEmpty) return;
    HapticFeedback.selectionClick();
    final wanted = widget.selected?.minute ?? 0;
    // Keep the minute when the new hour has it free.
    widget.onPick(
      free.firstWhere((t) => t.minute == wanted, orElse: () => free.first),
    );
  }

  void _pickMinute(TimeOfDay time) {
    HapticFeedback.selectionClick();
    widget.onPick(time);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final showing = _showing;

    if (widget.day == null || showing == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.nightlight_round, size: 16, color: colors.textMuted),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.day == null
                    ? 'Pick a date first.'
                    : _slots.isNotEmpty
                    ? 'Fully booked on this day. Pick another day.'
                    : _sameDay(widget.day!, DateTime.now())
                    ? 'Too late for today. Pick another day.'
                    : 'No times left on this day. Pick another day.',
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.textMuted,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final slots = _slots;
    final hours = <int>[];
    for (final s in slots) {
      if (!hours.contains(s.time.hour)) hours.add(s.time.hour);
    }
    final inHour = [
      for (final s in slots)
        if (s.time.hour == showing.hour) s,
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _PickerLabel('Your time')),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: widget.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_minuteLabel(showing)} ${showing.hour < 12 ? 'AM' : 'PM'}',
                  key: const Key('booking-time-readout'),
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            key: const Key('booking-hour-picker'),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in hours)
                _TimeChip(
                  key: Key('hour-$h'),
                  label: _hourLabel(h),
                  selected: h == showing.hour,
                  booked: !slots.any((s) => s.time.hour == h && s.free),
                  bookedMessage: '${_hourLabel(h)} is fully booked.',
                  accent: widget.accent,
                  onTap: () => _pickHour(h),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _Legend(accent: widget.accent),
          if (slots.any((s) => !s.free)) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _whyGreyedOut(widget.availability),
                    style: GoogleFonts.dmSans(
                      fontSize: 11.5,
                      height: 1.35,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 8.0;
              const perRow = 6;
              final width = (box.maxWidth - gap * (perRow - 1)) / perRow;
              return Wrap(
                key: const Key('booking-minute-picker'),
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final s in inHour)
                    SizedBox(
                      width: width,
                      child: _TimeChip(
                        key: Key('slot-${_hhmm(s.time)}'),
                        label: _minuteLabel(s.time),
                        selected: _isSameTime(s.time, showing),
                        booked: !s.free,
                        bookedMessage:
                            '${_minuteLabel(s.time)} ${s.time.hour < 12 ? 'AM' : 'PM'} is already booked.',
                        accent: widget.accent,
                        expand: true,
                        onTap: () => _pickMinute(s.time),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The key to the chips: free, yours, taken. Said with the chips' own look,
/// so nobody has to guess what grey means.
class _Legend extends StatelessWidget {
  final Color accent;
  const _Legend({required this.accent});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    Widget item(String label, Color fill, Color border) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: border),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
      ],
    );

    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        item('Available', Colors.transparent, colors.border),
        item('Your choice', accent, accent),
        item(
          'Booked',
          colors.borderSubtle.withValues(alpha: 0.55),
          Colors.transparent,
        ),
      ],
    );
  }
}

class _PickerLabel extends StatelessWidget {
  final String text;
  const _PickerLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: GoogleFonts.dmSans(
      fontSize: 10.5,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.8,
      color: context.appColors.textMuted,
    ),
  );
}

/// One hour or minute. Filled when chosen; greyed out when taken.
class _TimeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool booked;
  final bool expand;
  final String? bookedMessage;
  final Color accent;
  final VoidCallback onTap;

  const _TimeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.booked,
    required this.accent,
    required this.onTap,
    this.expand = false,
    this.bookedMessage,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ink = accent.computeLuminance() > 0.45
        ? const Color(0xFF0A0A0A)
        : Colors.white;
    final fill = booked
        ? colors.borderSubtle.withValues(alpha: 0.55)
        : selected
        ? accent
        : Colors.transparent;
    final border = booked
        ? Colors.transparent
        : selected
        ? accent
        : colors.border;

    return Semantics(
      button: true,
      excludeSemantics: true,
      enabled: !booked,
      selected: selected,
      onTap: booked ? null : onTap,
      label: booked ? '$label, already booked' : label,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          // A taken time says so when touched, rather than doing nothing.
          onTap: booked
              ? () => AppToast.showInfo(
                  context,
                  bookedMessage ?? 'That time is already booked.',
                )
              : onTap,
          child: Container(
            height: 40,
            padding: expand ? null : const EdgeInsets.symmetric(horizontal: 14),
            // Only fills its width when told to; in a Wrap it hugs its label.
            child: Center(
              widthFactor: expand ? null : 1,
              child: Text(
                label,
                maxLines: 1,
                style: GoogleFonts.outfit(
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                  color: booked
                      ? colors.textMuted.withValues(alpha: 0.6)
                      : selected
                      ? ink
                      : colors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _isSameTime(TimeOfDay a, TimeOfDay b) =>
    a.hour == b.hour && a.minute == b.minute;
