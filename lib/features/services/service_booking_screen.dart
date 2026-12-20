// lib/features/services/service_booking_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/brandkit/app_breakpoints.dart';
import '../../core/brandkit/app_theme_colors.dart';
import '../../core/brandkit/experiences.dart';
import '../../core/constants.dart';
import '../../core/models/booking_request.dart';
import '../../core/models/service.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/booking_repository.dart';
import '../../core/repositories/service_repository.dart';
import '../../features/catalogue/data/product_model.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/primary_button.dart';
import 'widgets/slot_picker.dart';

export 'widgets/slot_picker.dart'
    show openingSlots, slotIsBookable, timeIsWithinHours;

/// The booking form: what you are booking, when, and for how many.
class ServiceBookingScreen extends ConsumerStatefulWidget {
  const ServiceBookingScreen({super.key});

  @override
  ConsumerState<ServiceBookingScreen> createState() =>
      _ServiceBookingScreenState();
}

class _ServiceBookingScreenState extends ConsumerState<ServiceBookingScreen> {
  bool _agreed = false;
  bool _loading = false;
  String? _serviceId;
  DateTime? _day;
  TimeOfDay? _time;
  int _people = 2;
  final _noteController = TextEditingController();
  ProductVariant? _selectedVariant;
  final Set<String> _selectedAddonIds = {};

  double _calculateTotal(ServiceModel service) {
    double total = _selectedVariant?.price ?? service.price ?? 0.0;
    for (final addon in service.addons) {
      if (_selectedAddonIds.contains(addon.id)) {
        total += addon.price;
      }
    }
    return total;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _serviceId = GoRouterState.of(context).uri.queryParameters['serviceId'];
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  bool get _ready => _day != null && _time != null && _agreed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final id = _serviceId;

    if (id == null) {
      return Scaffold(
        backgroundColor: colors.scaffold,
        appBar: _bar(context, 'Book'),
        body: Center(
          child: EmptyState(
            iconData: Icons.event_busy_rounded,
            iconColor: colors.primaryRed,
            title: 'Nothing selected',
            subtitle: 'Pick something from the Book tab first.',
          ),
        ),
      );
    }

    final async = ref.watch(serviceByIdProvider(id));

    return async.when(
      loading: () => Scaffold(
        backgroundColor: colors.scaffold,
        appBar: _bar(context, 'Book'),
        body: Center(child: CircularProgressIndicator(color: colors.primaryRed)),
      ),
      error: (_, _) => Scaffold(
        backgroundColor: colors.scaffold,
        appBar: _bar(context, 'Book'),
        body: Center(
          child: EmptyState(
            iconData: Icons.wifi_off_rounded,
            iconColor: colors.primaryRed,
            title: 'Could not load this',
            subtitle: 'Check your connection and try again.',
            action: TextButton(
              onPressed: () => ref.invalidate(serviceByIdProvider(id)),
              child: Text(
                'Try again',
                style: TextStyle(color: colors.primaryRed),
              ),
            ),
          ),
        ),
      ),
      data: (found) {
        if (found == null) {
          return Scaffold(
            backgroundColor: colors.scaffold,
            appBar: _bar(context, 'Book'),
            body: Center(
              child: EmptyState(
                iconData: Icons.event_busy_rounded,
                iconColor: colors.primaryRed,
                title: 'No longer available',
                subtitle: 'Ask at the counter and they will sort you out.',
              ),
            ),
          );
        }
        return _form(found);
      },
    );
  }

  PreferredSizeWidget _bar(BuildContext context, String title) {
    final colors = context.appColors;
    return AppBar(
      backgroundColor: colors.scaffold,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleSpacing: 4,
      leading: IconButton(
        onPressed: () {
          HapticFeedback.lightImpact();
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
        title,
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
    );
  }

  Widget _form(BookableService found) {
    final colors = context.appColors;
    final service = found.service;
    final zone = found.zone;
    final accent = zone == null
        ? colors.primaryRed
        : colors.resolveZoneForeground(zone.color);

    if (_selectedVariant == null && service.variants.isNotEmpty) {
      _selectedVariant = service.variants.first;
    }
    final currentTotal = _calculateTotal(service);

    return Scaffold(
      backgroundColor: colors.scaffold,
      appBar: _bar(context, 'Book'),
      body: ListView(
        padding: EdgeInsets.fromLTRB(context.gutter, 16, context.gutter, 28),
        children: [
          // What is being booked, in the zone's own colour.
          _SummaryCard(
            service: service,
            zone: zone,
            accent: accent,
            price: currentTotal > 0 ? currentTotal : null,
            durationText: _selectedVariant?.label ?? service.durationText,
          ),
          const SizedBox(height: 26),

          _Label('Date'),
          const SizedBox(height: 10),
          BookingWeekCalendar(
            selected: _day,
            accent: accent,
            onPick: (day) => setState(() {
              _day = day;
              // A time that has gone by on the newly chosen day has to go.
              if (_time != null && !slotIsBookable(_time!, day)) _time = null;
            }),
          ),
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(child: _Label('Arriving at')),
              // The hours are the rule, so say them rather than just
              // leaving the other times out.
              Text(
                '${TimeOfDay(hour: AppConstants.bookingOpenHour, minute: 0).format(context)}'
                ' - '
                '${TimeOfDay(hour: AppConstants.bookingLastHour, minute: 0).format(context)}',
                style: GoogleFonts.dmSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BookingTimeWheel(
            day: _day,
            selected: _time,
            accent: accent,
            onPick: (t) => setState(() => _time = t),
          ),
          const SizedBox(height: 22),

          Row(
            children: [
              Expanded(child: _Label('How many of you')),
              _PeopleStepper(
                value: _people,
                accent: accent,
                onChanged: (v) => setState(() => _people = v),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // 1. Variant / Pass selection (if configured in POS or template)
          if (service.variants.isNotEmpty) ...[
            _Label('Choose Pass / Package'),
            const SizedBox(height: 10),
            Column(
              children: [
                for (int i = 0; i < service.variants.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _VariantCard(
                    variant: service.variants[i],
                    selected: _selectedVariant?.id == service.variants[i].id,
                    accent: accent,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedVariant = service.variants[i]);
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
          ],

          // 2. Addons / Hardware & Extras (if configured in POS or template)
          if (service.addons.isNotEmpty) ...[
            _Label('Hardware & Extras'),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < service.addons.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: colors.borderSubtle),
                    _AddonRow(
                      addon: service.addons[i],
                      selected: _selectedAddonIds.contains(service.addons[i].id),
                      accent: accent,
                      onToggle: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (_selectedAddonIds.contains(service.addons[i].id)) {
                            _selectedAddonIds.remove(service.addons[i].id);
                          } else {
                            _selectedAddonIds.add(service.addons[i].id);
                          }
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],

          _Label('Anything we should know?'),
          const SizedBox(height: 10),
          TextField(
            controller: _noteController,
            maxLines: 3,
            minLines: 2,
            style: GoogleFonts.dmSans(fontSize: 14, color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Birthday, a specific console, anything else',
              hintStyle: GoogleFonts.dmSans(
                fontSize: 13.5,
                color: colors.textMuted,
              ),
              filled: true,
              fillColor: colors.card,
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: colors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: accent, width: 1.4),
              ),
            ),
          ),

          if (service.rules != null) ...[
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 17, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      service.rules!,
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        height: 1.4,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          Text(
            'Nothing is charged now. Availability is not checked automatically, '
            'so message the venue if the time matters.',
            style: GoogleFonts.dmSans(
              fontSize: 12,
              height: 1.4,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 14),
          _TermsRow(
            value: _agreed,
            accent: accent,
            onChanged: (v) => setState(() => _agreed = v),
          ),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        service: service,
        day: _day,
        time: _time,
        people: _people,
        price: currentTotal > 0 ? currentTotal : null,
        ready: _ready,
        loading: _loading,
        onPressed: () => _confirm(found),
      ),
    );
  }

  Future<void> _confirm(BookableService found) async {
    if (!_ready) {
      final what = _day == null
          ? 'Pick a date first.'
          : _time == null
              ? 'Pick a time first.'
              : 'Agree to the terms to continue.';
      AppToast.showWarning(context, what);
      return;
    }

    final isLoggedIn = await ref.read(authRepositoryProvider).isLoggedIn();
    if (!isLoggedIn) {
      if (!mounted) return;
      _showSignInPrompt();
      return;
    }

    // Format 24-hr time HH:mm required by Rebuzz POS API
    final time24 =
        '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}';

    final total = _calculateTotal(found.service);
    final variantLabel = _selectedVariant?.label;
    final selectedAddonsList = found.service.addons
        .where((a) => _selectedAddonIds.contains(a.id))
        .map((a) => a.name)
        .toList();

    final noteParts = <String>[];
    if (variantLabel != null) {
      noteParts.add('Package: $variantLabel');
    }
    if (selectedAddonsList.isNotEmpty) {
      noteParts.add('Extras: ${selectedAddonsList.join(", ")}');
    }
    if (total > 0) {
      noteParts.add('Est. Total: ${AppConstants.formatPrice(total)}');
    }
    if (_noteController.text.trim().isNotEmpty) {
      noteParts.add('Note: ${_noteController.text.trim()}');
    }

    final serviceDisplayName = variantLabel != null
        ? '${found.service.name} ($variantLabel)'
        : found.service.name;

    final request = BookingRequest.create(
      serviceId: found.service.id,
      serviceName: serviceDisplayName,
      zoneId: found.zone?.id ?? '',
      zoneName: found.zone?.name ?? '',
      day: _day!,
      time: time24,
      people: _people,
      note: noteParts.join(' · '),
      price: total > 0 ? total : found.service.price,
    );

    setState(() => _loading = true);

    // Only the customer's own bookings are visible to the app, so this
    // catches a repeat by them, not a slot someone else has taken.
    final mine = await ref.read(bookingRepositoryProvider).mine();
    if (!mounted) return;
    if (mine.any((r) => r.isOpenAt(request.day, request.time)) &&
        !await _confirmRepeat(request)) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final created = await ref.read(bookingRepositoryProvider).submit(request);
      ref.invalidate(myBookingsProvider);
      if (!mounted) return;
      setState(() => _loading = false);
      _showSuccess(found, created);
    } on BookingDeliveryException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.showError(context, e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.showError(context, 'Could not complete booking: $e');
    }
  }

  Future<bool> _confirmRepeat(BookingRequest request) async {
    if (!mounted) return false;
    final colors = context.appColors;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        title: Text(
          'You already have a booking then',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        content: Text(
          'There is already a booking of yours on '
          '${DateFormat('EEE, d MMM').format(request.day)} at '
          '${request.displayTime}. Book another one anyway?',
          style: GoogleFonts.dmSans(fontSize: 13.5, color: colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Go back',
              style: GoogleFonts.dmSans(color: colors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Book anyway',
              style: GoogleFonts.dmSans(
                fontWeight: FontWeight.w700,
                color: colors.primaryRed,
              ),
            ),
          ),
        ],
      ),
    );
    return yes == true;
  }

  void _showSignInPrompt() {
    final colors = context.appColors;
    showModalBottomSheet(
      context: context,
      backgroundColor: colors.scaffold,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primaryRed.withValues(alpha: 0.15),
                border: Border.all(
                  color: colors.primaryRed.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 28,
                color: colors.primaryRed,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sign in to Book',
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Please sign in or create an account so Arcade Hub can register your appointment and send you updates.',
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                height: 1.4,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              label: 'Sign In',
              onPressed: () {
                Navigator.pop(ctx);
                context.push('/login');
              },
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'Cancel',
                style: GoogleFonts.dmSans(color: colors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Appointment successfully created in the POS appointments system.
  void _showSuccess(BookableService found, BookingRequest created) {
    final colors = context.appColors;
    final zone = found.zone;
    final accent = zone == null
        ? colors.primaryRed
        : colors.resolveZoneForeground(zone.color);

    showModalBottomSheet(
      context: context,
      backgroundColor: colors.scaffold,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          24 + MediaQuery.viewPaddingOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.15),
                border: Border.all(
                  color: accent.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.check_circle_rounded,
                size: 30,
                color: accent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Booking Submitted!',
              style: GoogleFonts.outfit(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your appointment for ${found.service.name} on '
              '${DateFormat('EEE, d MMM').format(_day!)} at ${created.displayTime} '
              'has been sent to Arcade Hub. Message us on WhatsApp to check '
              'the slot.',
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                height: 1.45,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 22),
            PrimaryButton(
              label: 'View My Bookings',
              onPressed: () {
                Navigator.pop(ctx);
                context.push('/bookings');
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                launchUrl(
                  whatsappUriFor(created),
                  mode: LaunchMode.externalApplication,
                );
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
              label: const Text('Chat with Venue on WhatsApp'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                foregroundColor: colors.textPrimary,
                side: BorderSide(color: colors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: GoogleFonts.dmSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/book');
                }
              },
              child: Text(
                'Done',
                style: GoogleFonts.dmSans(color: colors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section heading above each field.
class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: GoogleFonts.dmSans(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: context.appColors.textMuted,
      ),
    );
  }
}

/// What is being booked: zone, name, duration and price.
class _SummaryCard extends StatelessWidget {
  final ServiceModel service;
  final ArcadeExperience? zone;
  final Color accent;
  final double? price;
  final String? durationText;

  const _SummaryCard({
    required this.service,
    required this.zone,
    required this.accent,
    this.price,
    this.durationText,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final effectivePrice = price ?? service.price;
    final effectiveDuration = durationText ?? service.durationText;

    return Container(
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
        boxShadow: colors.cardShadow,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (zone != null) ...[
                      Row(
                        children: [
                          Icon(zone!.iconData, size: 14, color: accent),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              zone!.name.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.dmSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                    ],
                    Text(
                      service.name,
                      style: GoogleFonts.outfit(
                        fontSize: 21,
                        height: 1.15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      service.description,
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (effectiveDuration != null)
                          Expanded(
                            child: Row(
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: colors.textMuted,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    effectiveDuration,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          const Spacer(),
                        const SizedBox(width: 10),
                        Text(
                          effectivePrice != null
                              ? AppConstants.formatPrice(effectivePrice)
                              : 'On request',
                          maxLines: 1,
                          style: GoogleFonts.outfit(
                            fontSize: effectivePrice != null ? 18 : 13,
                            fontWeight: FontWeight.w900,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeopleStepper extends StatelessWidget {
  final int value;
  final Color accent;
  final ValueChanged<int> onChanged;

  const _PeopleStepper({
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          _step(
            context,
            Icons.remove_rounded,
            value > 1 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 30,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: colors.textPrimary,
              ),
            ),
          ),
          _step(
            context,
            Icons.add_rounded,
            value < 30 ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }

  Widget _step(BuildContext context, IconData icon, VoidCallback? onTap) {
    final colors = context.appColors;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap();
            },
      child: SizedBox(
        width: 40,
        height: 52,
        child: Icon(
          icon,
          size: 18,
          color: onTap == null ? colors.textMuted : accent,
        ),
      ),
    );
  }
}

/// Tappable terms row with a box that matches the zone colour.
class _TermsRow extends StatelessWidget {
  final bool value;
  final Color accent;
  final ValueChanged<bool> onChanged;

  const _TermsRow({
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ink = accent.computeLuminance() > 0.45
        ? const Color(0xFF0A0A0A)
        : Colors.white;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: value ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: value ? accent : colors.border,
                  width: 1.6,
                ),
              ),
              child: value
                  ? Icon(Icons.check_rounded, size: 15, color: ink)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'I agree to the venue rules and cancellation terms.',
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  height: 1.35,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sticky footer: a recap of the choices, then Confirm.
class _BottomBar extends StatelessWidget {
  final ServiceModel service;
  final DateTime? day;
  final TimeOfDay? time;
  final int people;
  final double? price;
  final bool ready;
  final bool loading;
  final VoidCallback onPressed;

  const _BottomBar({
    required this.service,
    required this.day,
    required this.time,
    required this.people,
    this.price,
    required this.ready,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final effectivePrice = price ?? service.price;
    final parts = [
      if (day != null) DateFormat('EEE d MMM').format(day!),
      if (time != null) time!.format(context),
      '$people ${people == 1 ? 'person' : 'people'}',
    ];

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colors.scaffold,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  parts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              if (effectivePrice != null)
                Text(
                  AppConstants.formatPrice(effectivePrice),
                  style: GoogleFonts.outfit(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: colors.textPrimary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Opacity(
            // Stays tappable so the button can say what is missing.
            opacity: ready ? 1 : 0.55,
            child: PrimaryButton(
              label: 'Request booking',
              loading: loading,
              icon: const Icon(Icons.event_available_rounded,
                  size: 17, color: Colors.white),
              onPressed: onPressed,
            ),
          ),
        ],
      ),
    );
  }
}

/// Variant selection card (Duration Passes & Tiers from POS).
class _VariantCard extends StatelessWidget {
  final ProductVariant variant;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _VariantCard({
    required this.variant,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : colors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : colors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 16,
              color: selected ? accent : colors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                variant.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? accent.withValues(alpha: 0.2) : colors.borderSubtle,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                AppConstants.formatPrice(variant.price),
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: selected ? accent : colors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add-on extras row (Hardware, extra controllers, snack bundles).
class _AddonRow extends StatelessWidget {
  final ProductAddon addon;
  final bool selected;
  final Color accent;
  final VoidCallback onToggle;

  const _AddonRow({
    required this.addon,
    required this.selected,
    required this.accent,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              size: 20,
              color: selected ? accent : colors.textMuted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                addon.name,
                style: GoogleFonts.dmSans(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Text(
              '+ ${AppConstants.formatPrice(addon.price)}',
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: selected ? accent : colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
