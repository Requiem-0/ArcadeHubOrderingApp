// lib/features/services/widgets/slot_picker.dart
// Date and time picking, shared by the booking form and rescheduling.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/brandkit/app_theme_colors.dart';
import '../../../core/constants.dart';

/// How far ahead the calendar will page. Bookings further out than this
/// are a phone call.
const int bookingWeeksAhead = 8;

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// A week at a time, the way a calendar reads: seven columns across the full
/// width, paged with the arrows. Days already gone are not selectable.
class BookingWeekCalendar extends StatefulWidget {
  final DateTime? selected;
  final Color accent;
  final int weeksAhead;
  final ValueChanged<DateTime> onPick;

  const BookingWeekCalendar({
    super.key,
    required this.selected,
    required this.accent,
    this.weeksAhead = bookingWeeksAhead,
    required this.onPick,
  });

  @override
  State<BookingWeekCalendar> createState() => _BookingWeekCalendarState();
}

class _BookingWeekCalendarState extends State<BookingWeekCalendar> {
  // Weeks run Sunday to Saturday.
  static DateTime _weekOf(DateTime day) =>
      _dayOnly(day).subtract(Duration(days: day.weekday % 7));

  late DateTime _week;

  @override
  void initState() {
    super.initState();
    _week = _weekOf(widget.selected ?? DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final today = _dayOnly(DateTime.now());
    final thisWeek = _weekOf(today);
    final lastWeek = thisWeek.add(Duration(days: 7 * widget.weeksAhead));
    final days = [for (var i = 0; i < 7; i++) _week.add(Duration(days: i))];
    final canGoBack = _week.isAfter(thisWeek);
    final canGoOn = _week.isBefore(lastWeek);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          // Month, plus the two arrows that page the week.
          Row(
            children: [
              _Arrow(
                icon: Icons.chevron_left_rounded,
                enabled: canGoBack,
                onTap: () => _shift(-7),
              ),
              Expanded(
                child: Text(
                  _monthLabel(days.first, days.last),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              _Arrow(
                icon: Icons.chevron_right_rounded,
                enabled: canGoOn,
                onTap: () => _shift(7),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final day in days)
                Expanded(
                  child: _DayCell(
                    day: day,
                    selected:
                        widget.selected != null && _sameDay(widget.selected!, day),
                    isToday: _sameDay(day, today),
                    past: day.isBefore(today),
                    accent: widget.accent,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onPick(day);
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _shift(int days) {
    HapticFeedback.selectionClick();
    setState(() => _week = _week.add(Duration(days: days)));
  }

  /// "October" on its own, or "Oct - Nov" for a week that straddles two.
  String _monthLabel(DateTime first, DateTime last) {
    final year = DateFormat('y').format(first);
    if (first.month == last.month) {
      return '${DateFormat('MMMM').format(first)} $year';
    }
    return '${DateFormat('MMM').format(first)} - '
        '${DateFormat('MMM').format(last)} $year';
  }
}

/// One of the two week arrows.
class _Arrow extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _Arrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 34,
        height: 30,
        child: Icon(
          icon,
          size: 22,
          color: enabled ? colors.textPrimary : colors.borderSubtle,
        ),
      ),
    );
  }
}

/// Weekday letter over the date. Filled when chosen, ringed when it is today.
class _DayCell extends StatelessWidget {
  final DateTime day;
  final bool selected;
  final bool isToday;
  final bool past;
  final Color accent;
  final VoidCallback onTap;

  const _DayCell({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.past,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    // The filled cell carries the zone colour, so ink follows the fill.
    final ink = accent.computeLuminance() > 0.45
        ? const Color(0xFF0A0A0A)
        : Colors.white;

    return Column(
      children: [
        Text(
          DateFormat('E').format(day).substring(0, 1),
          style: GoogleFonts.dmSans(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: colors.textMuted,
          ),
        ),
        const SizedBox(height: 5),
        InkResponse(
          onTap: past ? null : onTap,
          radius: 24,
          containedInkWell: true,
          customBorder: const CircleBorder(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? accent : Colors.transparent,
              border: isToday && !selected
                  ? Border.all(color: accent, width: 1.4)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: selected
                    ? ink
                    : past
                        ? colors.borderSubtle
                        : colors.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

int _minutesOf(TimeOfDay t) => t.hour * 60 + t.minute;

int get _openMinute => AppConstants.bookingOpenHour * 60;
int get _lastMinute => AppConstants.bookingLastHour * 60;

/// Every time the venue offers, from open to close.
List<TimeOfDay> openingSlots() => [
      for (var m = _openMinute;
          m <= _lastMinute;
          m += AppConstants.bookingSlotMinutes)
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

/// Hour and minute, one flick each. Two short wheels rather than a grid of
/// times or a dialog: any arrival inside opening hours is two gestures away,
/// and nothing the venue is closed for is ever on the wheel.
class BookingTimeWheel extends StatefulWidget {
  final DateTime? day;
  final TimeOfDay? selected;
  final Color accent;
  final ValueChanged<TimeOfDay> onPick;

  const BookingTimeWheel({
    super.key,
    required this.day,
    required this.selected,
    required this.accent,
    required this.onPick,
  });

  @override
  State<BookingTimeWheel> createState() => _BookingTimeWheelState();
}

class _BookingTimeWheelState extends State<BookingTimeWheel> {
  static const double _itemExtent = 38;

  final _hourController = FixedExtentScrollController();
  final _minuteController = FixedExtentScrollController();

  @override
  void initState() {
    super.initState();
    // Land on a real time straight away, so choosing one is a correction
    // rather than another step.
    WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
  }

  @override
  void didUpdateWidget(BookingTimeWheel old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day || old.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
    }
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  /// All the times still on offer for the chosen day.
  List<TimeOfDay> get _times => [
        for (final t in openingSlots())
          if (widget.day == null || slotIsBookable(t, widget.day!)) t,
      ];

  List<int> get _hours {
    final seen = <int>[];
    for (final t in _times) {
      if (!seen.contains(t.hour)) seen.add(t.hour);
    }
    return seen;
  }

  List<int> _minutesFor(int hour) =>
      [for (final t in _times) if (t.hour == hour) t.minute];

  /// The time the wheels are showing, which is the chosen one when it is
  /// still available, and the first one left otherwise.
  TimeOfDay? get _showing {
    final times = _times;
    if (times.isEmpty) return null;
    final chosen = widget.selected;
    if (chosen != null && times.any((t) => _isSameTime(t, chosen))) {
      return chosen;
    }
    return times.first;
  }

  /// Keeps the wheels, and the booking, on the same time.
  void _settle() {
    final showing = _showing;
    if (showing == null || !mounted) return;
    if (widget.selected == null || !_isSameTime(widget.selected!, showing)) {
      widget.onPick(showing);
    }
    _scrollTo(_hourController, _hours.indexOf(showing.hour));
    _scrollTo(_minuteController, _minutesFor(showing.hour).indexOf(showing.minute));
  }

  void _scrollTo(FixedExtentScrollController controller, int index) {
    if (index < 0 || !controller.hasClients) return;
    if (controller.selectedItem != index) controller.jumpToItem(index);
  }

  void _pickHour(int index) {
    final hours = _hours;
    if (index < 0 || index >= hours.length) return;
    final hour = hours[index];
    final minutes = _minutesFor(hour);
    final wanted = widget.selected?.minute ?? 0;
    // Keep the minute where the wheel left it when that hour still has it.
    final minute = minutes.contains(wanted) ? wanted : minutes.first;
    widget.onPick(TimeOfDay(hour: hour, minute: minute));
  }

  void _pickMinute(int index) {
    final showing = _showing;
    if (showing == null) return;
    final minutes = _minutesFor(showing.hour);
    if (index < 0 || index >= minutes.length) return;
    widget.onPick(TimeOfDay(hour: showing.hour, minute: minutes[index]));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final showing = _showing;

    if (showing == null) {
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
                'Too late for today. Pick another day.',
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

    final hours = _hours;
    final minutes = _minutesFor(showing.hour);

    return Container(
      height: _itemExtent * 3 + 16,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The band marks what is chosen, so neither wheel needs a label.
          Container(
            height: _itemExtent,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: widget.accent.withValues(alpha: 0.4)),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _Wheel(
                  key: const Key('booking-hour-wheel'),
                  controller: _hourController,
                  count: hours.length,
                  onChanged: _pickHour,
                  align: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 10),
                  labelAt: (i) => _hourLabel(context, hours[i]),
                  selectedAt: (i) => hours[i] == showing.hour,
                ),
              ),
              Text(
                ':',
                style: GoogleFonts.outfit(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: colors.textMuted,
                ),
              ),
              Expanded(
                child: _Wheel(
                  key: const Key('booking-minute-wheel'),
                  controller: _minuteController,
                  count: minutes.length,
                  onChanged: _pickMinute,
                  align: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 10),
                  labelAt: (i) => minutes[i].toString().padLeft(2, '0'),
                  selectedAt: (i) => minutes[i] == showing.minute,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// "3 PM" rather than "15", with the meridiem on the hour so no third wheel
  /// is needed.
  String _hourLabel(BuildContext context, int hour) =>
      TimeOfDay(hour: hour, minute: 0).format(context).replaceFirst(':00', '');
}

/// One column of the time wheel.
class _Wheel extends StatelessWidget {
  final FixedExtentScrollController controller;
  final int count;
  final ValueChanged<int> onChanged;
  final String Function(int index) labelAt;
  final bool Function(int index) selectedAt;
  final Alignment align;
  final EdgeInsets padding;

  const _Wheel({
    super.key,
    required this.controller,
    required this.count,
    required this.onChanged,
    required this.labelAt,
    required this.selectedAt,
    required this.align,
    required this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: _BookingTimeWheelState._itemExtent,
      physics: const FixedExtentScrollPhysics(),
      diameterRatio: 1.6,
      perspective: 0.004,
      overAndUnderCenterOpacity: 0.45,
      onSelectedItemChanged: onChanged,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (context, i) {
          if (i < 0 || i >= count) return null;
          final on = selectedAt(i);
          return Container(
            alignment: align,
            padding: padding,
            child: Text(
              labelAt(i),
              maxLines: 1,
              style: GoogleFonts.outfit(
                fontSize: on ? 19 : 17,
                fontWeight: on ? FontWeight.w900 : FontWeight.w700,
                color: on ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          );
        },
      ),
    );
  }
}

bool _isSameTime(TimeOfDay a, TimeOfDay b) =>
    a.hour == b.hour && a.minute == b.minute;
