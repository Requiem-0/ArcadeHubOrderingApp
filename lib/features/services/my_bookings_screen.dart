// lib/features/services/my_bookings_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/brandkit/app_breakpoints.dart';
import '../../core/brandkit/app_theme_colors.dart';
import '../../core/brandkit/experiences.dart';
import '../../core/models/booking_request.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/booking_repository.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/primary_button.dart';
import 'widgets/slot_picker.dart';

/// Customer bookings screen. Displays real-time appointments from the Rebuzz POS backend.
class MyBookingsScreen extends ConsumerWidget {
  const MyBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final loggedInAsync = ref.watch(isLoggedInStateProvider);

    return Scaffold(
      backgroundColor: colors.scaffold,
      appBar: AppBar(
        backgroundColor: colors.scaffold,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 4,
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/book');
            }
          },
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: colors.textPrimary,
            size: 20,
          ),
        ),
        title: Text(
          'My Bookings',
          style: GoogleFonts.outfit(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.6,
            color: colors.textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.borderSubtle),
        ),
      ),
      body: loggedInAsync.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: colors.primaryRed)),
        error: (_, _) => _buildGuestState(context, colors),
        data: (isLoggedIn) {
          if (!isLoggedIn) {
            return _buildGuestState(context, colors);
          }
          return _buildBookingsList(context, ref, colors);
        },
      ),
    );
  }

  Widget _buildGuestState(BuildContext context, AppThemeColors colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primaryRed.withValues(alpha: 0.12),
              ),
              child: Icon(
                Icons.calendar_today_rounded,
                size: 30,
                color: colors.primaryRed,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Sign in to View Bookings',
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Please sign in or create an account to view and manage your Arcade Hub appointments.',
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                height: 1.4,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 180,
              child: PrimaryButton(
                label: 'Sign In',
                onPressed: () => context.push('/login'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookingsList(
    BuildContext context,
    WidgetRef ref,
    AppThemeColors colors,
  ) {
    final async = ref.watch(myBookingsProvider);

    return RefreshIndicator(
      color: colors.primaryRed,
      onRefresh: () => ref.refresh(myBookingsProvider.future),
      child: async.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: colors.primaryRed)),
        error: (err, _) => Center(
          child: EmptyState(
            iconData: Icons.event_busy_rounded,
            iconColor: colors.primaryRed,
            title: 'Could not load your bookings',
            subtitle: err.toString(),
            action: TextButton(
              onPressed: () => ref.invalidate(myBookingsProvider),
              child: Text(
                'Try again',
                style: TextStyle(color: colors.primaryRed),
              ),
            ),
          ),
        ),
        data: (requests) {
          if (requests.isEmpty) {
            return Center(
              child: EmptyState(
                iconData: Icons.event_available_rounded,
                iconColor: colors.primaryRed,
                title: 'No bookings yet',
                subtitle:
                    'Your appointments and station bookings will show up here.',
                action: TextButton(
                  onPressed: () => context.go('/book'),
                  child: Text(
                    'Book something',
                    style: TextStyle(color: colors.primaryRed),
                  ),
                ),
              ),
            );
          }

          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              context.gutter,
              16,
              context.gutter,
              40,
            ),
            itemCount: requests.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.sync_rounded,
                        size: 14,
                        color: colors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Live appointment status. Pull down to refresh.',
                          style: GoogleFonts.dmSans(
                            fontSize: 12.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return _RequestCard(request: requests[i - 1]);
            },
          );
        },
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  final BookingRequest request;

  const _RequestCard({required this.request});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final zone = kArcadeExperiences.where((e) => e.id == request.zoneId);
    final accent = zone.isEmpty
        ? colors.primaryRed
        : colors.resolveZoneForeground(zone.first.color);
    final off =
        request.status == BookingStatus.cancelled ||
        request.status == BookingStatus.declined ||
        request.status == BookingStatus.noShow;

    return Opacity(
      opacity: off ? 0.6 : 1,
      child: Container(
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.border),
          boxShadow: colors.cardShadow,
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: off ? colors.borderSubtle : accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              request.serviceName,
                              style: GoogleFonts.outfit(
                                fontSize: 16.5,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _StatusPill(status: request.status),
                        ],
                      ),
                      const SizedBox(height: 7),
                      _line(
                        context,
                        Icons.event_rounded,
                        '${DateFormat('EEE, d MMM yyyy').format(request.day)} · ${request.displayTime}',
                      ),
                      const SizedBox(height: 4),
                      _line(
                        context,
                        Icons.group_rounded,
                        '${request.people} ${request.people == 1 ? 'person' : 'people'}'
                        '${request.zoneName.isEmpty ? '' : ' · ${request.zoneName}'}',
                      ),
                      if (request.employeeName != null &&
                          request.employeeName!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _line(
                          context,
                          Icons.badge_outlined,
                          'Host: ${request.employeeName}',
                        ),
                      ],
                      if (request.note != null && request.note!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _line(
                          context,
                          Icons.sticky_note_2_rounded,
                          request.note!,
                        ),
                      ],
                      if (request.isOpen) ...[
                        const SizedBox(height: 10),
                        Divider(height: 1, color: colors.borderSubtle),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () =>
                                  _openRescheduleSheet(context, ref),
                              icon: const Icon(
                                Icons.edit_calendar_rounded,
                                size: 14,
                              ),
                              label: Text(
                                'Reschedule',
                                style: GoogleFonts.dmSans(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                foregroundColor: accent,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: () => _openWhatsApp(context),
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 14,
                              ),
                              label: Text(
                                'Chat',
                                style: GoogleFonts.dmSans(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                foregroundColor: colors.textSecondary,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () => _cancel(context, ref),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Cancel',
                                style: GoogleFonts.dmSans(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.primaryRed,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(BuildContext context, IconData icon, String text) {
    final colors = context.appColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1.5),
          child: Icon(icon, size: 13, color: colors.textMuted),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.dmSans(
              fontSize: 12.5,
              height: 1.35,
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  void _openWhatsApp(BuildContext context) {
    HapticFeedback.lightImpact();
    launchUrl(whatsappUriFor(request), mode: LaunchMode.externalApplication);
  }

  Future<void> _openRescheduleSheet(BuildContext context, WidgetRef ref) async {
    HapticFeedback.selectionClick();
    final colors = context.appColors;
    final zone = kArcadeExperiences.where((e) => e.id == request.zoneId);
    final accent = zone.isEmpty
        ? colors.primaryRed
        : colors.resolveZoneForeground(zone.first.color);

    final picked = await showModalBottomSheet<_NewSlot>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colors.scaffold,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RescheduleSheet(request: request, accent: accent),
    );
    if (picked == null) return;

    final time24 =
        '${picked.time.hour.toString().padLeft(2, '0')}:${picked.time.minute.toString().padLeft(2, '0')}';
    try {
      await ref
          .read(bookingRepositoryProvider)
          .reschedule(
            id: request.id,
            day: picked.day,
            time: time24,
            note: BookingRequest.noteWithRescheduleReason(
              request.note,
              picked.reason,
            ),
          );
      ref.invalidate(myBookingsProvider);
      if (context.mounted) {
        AppToast.showSuccess(
          context,
          'Booking rescheduled to ${DateFormat('EEE, d MMM').format(picked.day)} at ${picked.time.format(context)}',
        );
      }
    } on BookingDeliveryException catch (e) {
      if (context.mounted) AppToast.showError(context, e.message);
    } catch (e) {
      if (context.mounted) {
        AppToast.showError(context, 'Failed to reschedule: $e');
      }
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final colors = context.appColors;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        title: Text(
          'Cancel this appointment?',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        content: Text(
          'Are you sure you want to cancel this booking?',
          style: GoogleFonts.dmSans(fontSize: 13.5, color: colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Keep it',
              style: GoogleFonts.dmSans(color: colors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Yes, Cancel',
              style: GoogleFonts.dmSans(
                fontWeight: FontWeight.w700,
                color: colors.primaryRed,
              ),
            ),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(bookingRepositoryProvider).cancel(request.id);
      ref.invalidate(myBookingsProvider);
      if (context.mounted) {
        AppToast.showSuccess(context, 'Appointment cancelled');
      }
    } on BookingDeliveryException catch (e) {
      if (context.mounted) AppToast.showError(context, e.message);
    } catch (e) {
      if (context.mounted) {
        AppToast.showError(context, 'Failed to cancel appointment: $e');
      }
    }
  }
}

/// Where the appointment stands. Maps from Rebuzz POS statuses.
class _StatusPill extends StatelessWidget {
  final BookingStatus status;

  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final (label, fill) = switch (status) {
      BookingStatus.requested => ('Pending', const Color(0xFFF59E0B)),
      BookingStatus.confirmed => ('Confirmed', const Color(0xFF22C55E)),
      BookingStatus.completed => ('Completed', const Color(0xFF3B82F6)),
      BookingStatus.declined => ('Declined', colors.primaryRed),
      BookingStatus.cancelled => ('Cancelled', colors.textMuted),
      BookingStatus.noShow => ('No-show', colors.textMuted),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: fill.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fill.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: fill,
        ),
      ),
    );
  }
}

/// A line on the Book tab: how many bookings are still to come.
class PendingRequestsStrip extends ConsumerWidget {
  const PendingRequestsStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final waiting =
        ref
            .watch(myBookingsProvider)
            .valueOrNull
            ?.where((r) => r.status == BookingStatus.requested) ??
        const <BookingRequest>[];
    if (waiting.isEmpty) return const SizedBox.shrink();

    final count = waiting.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push('/bookings'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 17,
                  color: colors.primaryRed,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    count == 1
                        ? '1 upcoming booking'
                        : '$count upcoming bookings',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the customer chose on the reschedule sheet.
typedef _NewSlot = ({DateTime day, TimeOfDay time, String reason});

/// Moving a booking, with the same date and time limits as making one.
class _RescheduleSheet extends ConsumerStatefulWidget {
  final BookingRequest request;
  final Color accent;

  const _RescheduleSheet({required this.request, required this.accent});

  @override
  ConsumerState<_RescheduleSheet> createState() => _RescheduleSheetState();
}

class _RescheduleSheetState extends ConsumerState<_RescheduleSheet> {
  final _reasonController = TextEditingController();
  late DateTime _day;
  TimeOfDay? _time;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _day = widget.request.day.isBefore(today) ? today : widget.request.day;

    final parts = widget.request.time.split(':');
    final hour = int.tryParse(parts.first);
    final minute = parts.length > 1 ? int.tryParse(parts[1]) : null;
    if (hour != null && minute != null) {
      _time = TimeOfDay(hour: hour, minute: minute);
    }
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    final time = _time;
    if (time == null || !slotIsBookable(time, _day)) {
      AppToast.showWarning(context, 'Pick a time first.');
      return;
    }
    Navigator.pop<_NewSlot>(context, (
      day: _day,
      time: time,
      reason: _reasonController.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reschedule Booking',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.request.serviceName,
            style: GoogleFonts.dmSans(fontSize: 13, color: colors.textMuted),
          ),
          const SizedBox(height: 18),
          BookingDateStrip(
            selected: _day,
            accent: widget.accent,
            onPick: (day) => setState(() {
              _day = day;
              if (_time != null && !slotIsBookable(_time!, day)) _time = null;
            }),
          ),
          const SizedBox(height: 12),
          BookingTimePicker(
            day: _day,
            selected: _time,
            accent: widget.accent,
            availability: ref
                .watch(
                  bookingAvailabilityProvider((
                    day: _day,
                    productId: widget.request.productId,
                  )),
                )
                .valueOrNull,
            onPick: (t) => setState(() => _time = t),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _reasonController,
            decoration: InputDecoration(
              labelText: 'Reason (optional)',
              hintText: 'e.g. running 30 mins late',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(label: 'Confirm Reschedule', onPressed: _submit),
        ],
      ),
    );
  }
}
