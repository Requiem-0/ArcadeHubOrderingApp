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
import '../../shared/widgets/app_network_image.dart';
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
  final _phoneController = TextEditingController();
  final _phone2Controller = TextEditingController();
  bool _showSecondPhone = false;
  bool _showNote = false;
  bool _savedPhoneOnProfile = false;
  String? _phoneError;
  String? _phone2Error;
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
  void initState() {
    super.initState();
    // Open on a day that still has times, so the picker never starts on
    // hours that have already gone: today, or tomorrow once today is over.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _day = openingSlots().any((t) => slotIsBookable(t, today, now: now))
        ? today
        : today.add(const Duration(days: 1));
    // Start from the number on the customer's profile, if there is one.
    ref
        .read(currentUserProvider.future)
        .then((me) {
          if (!mounted || me == null) return;
          final phone = me.phone?.trim() ?? '';
          _savedPhoneOnProfile = phone.isNotEmpty;
          if (phone.isNotEmpty && _phoneController.text.isEmpty) {
            setState(() => _phoneController.text = phone);
          }
        })
        .catchError((_) {});
  }

  /// A phone number someone could actually be called on: 7 to 15 digits,
  /// with spaces, dashes, brackets and a leading + allowed.
  static String? _phoneProblem(String raw, {required bool required}) {
    final text = raw.trim();
    if (text.isEmpty) return required ? 'Enter a phone number' : null;
    if (!RegExp(r'^\+?[\d\s\-()]+$').hasMatch(text)) {
      return 'Use digits only';
    }
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7 || digits.length > 15) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _serviceId = GoRouterState.of(context).uri.queryParameters['serviceId'];
  }

  @override
  void dispose() {
    _noteController.dispose();
    _phoneController.dispose();
    _phone2Controller.dispose();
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
        body: Center(
          child: CircularProgressIndicator(color: colors.primaryRed),
        ),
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
    final availability = _day == null
        ? null
        : ref
              .watch(
                bookingAvailabilityProvider((
                  day: _day!,
                  productId: service.posProductId,
                )),
              )
              .valueOrNull;

    // Steps number themselves in the order they are laid out below, so a
    // page without a package or extras still counts 1, 2, 3.
    var stepNumber = 0;
    _StepHeader head(String title, {String? hint, Widget? trailing}) =>
        _StepHeader(
          number: ++stepNumber,
          title: title,
          hint: hint,
          trailing: trailing,
          accent: accent,
        );

    return Scaffold(
      backgroundColor: colors.scaffold,
      appBar: _bar(context, 'Book'),
      body: ListView(
        padding: EdgeInsets.fromLTRB(context.gutter, 16, context.gutter, 28),
        children: [
          // What is being booked, as a poster in the zone's own colour.
          _Hero(
            service: service,
            zone: zone,
            accent: accent,
            price: currentTotal > 0 ? currentTotal : null,
            durationText: _selectedVariant?.label ?? service.durationText,
            durationMinutes: availability?.durationMinutes,
            imageUrl: service.imageUrl,
          ),
          // The stand-in line a POS product gets when it has no description
          // says nothing, so it is not repeated here.
          if (service.description.trim().isNotEmpty &&
              service.description != 'Bookable experience at Arcade Hub') ...[
            const SizedBox(height: 12),
            Text(
              service.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                fontSize: 13.5,
                height: 1.45,
                color: colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 22),

          // 1. Variant / Pass selection (if configured in POS or template)
          if (service.variants.isNotEmpty) ...[
            head('Choose your package'),
            const SizedBox(height: 12),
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
            const SizedBox(height: 22),
          ],

          head('Choose a date'),
          const SizedBox(height: 12),
          BookingDateStrip(
            selected: _day,
            accent: accent,
            onPick: (day) => setState(() {
              _day = day;
              // A time that has gone by on the newly chosen day has to go.
              if (_time != null && !slotIsBookable(_time!, day)) _time = null;
            }),
          ),
          const SizedBox(height: 22),

          head(
            'Choose a time',
            // The hours are the rule, so say them rather than just leaving
            // the other times out.
            hint:
                '${TimeOfDay(hour: AppConstants.bookingOpenHour, minute: 0).format(context)}'
                ' - '
                '${TimeOfDay(hour: AppConstants.bookingLastHour, minute: 0).format(context)}',
          ),
          const SizedBox(height: 12),
          BookingTimePicker(
            day: _day,
            selected: _time,
            accent: accent,
            availability: availability,
            onPick: (t) => setState(() => _time = t),
          ),
          const SizedBox(height: 22),

          head(
            'Guests',
            trailing: _PeopleStepper(
              value: _people,
              accent: accent,
              compact: true,
              onChanged: (v) => setState(() => _people = v),
            ),
          ),
          const SizedBox(height: 22),

          // 2. Addons / Hardware & Extras (if configured in POS or template)
          if (service.addons.isNotEmpty) ...[
            head('Add extras', hint: 'Optional'),
            const SizedBox(height: 12),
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
                      selected: _selectedAddonIds.contains(
                        service.addons[i].id,
                      ),
                      accent: accent,
                      onToggle: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (_selectedAddonIds.contains(
                            service.addons[i].id,
                          )) {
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
            const SizedBox(height: 22),
          ],

          head(
            'Contact number',
            trailing: _showSecondPhone
                ? null
                : TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setState(() => _showSecondPhone = true),
                    icon: Icon(Icons.add_rounded, size: 16, color: accent),
                    label: Text(
                      'Add another',
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          _PhoneField(
            controller: _phoneController,
            hint: 'e.g. 98XXXXXXXX',
            error: _phoneError,
            accent: accent,
            onChanged: () {
              if (_phoneError != null) setState(() => _phoneError = null);
            },
          ),
          if (_showSecondPhone) ...[
            const SizedBox(height: 12),
            _PhoneField(
              controller: _phone2Controller,
              hint: 'Another number (optional)',
              error: _phone2Error,
              accent: accent,
              onChanged: () {
                if (_phone2Error != null) setState(() => _phone2Error = null);
              },
              onRemove: () => setState(() {
                _showSecondPhone = false;
                _phone2Controller.clear();
                _phone2Error = null;
              }),
            ),
          ],
          const SizedBox(height: 22),

          if (!_showNote && _noteController.text.trim().isEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _showNote = true),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.edit_note_rounded,
                      size: 20,
                      color: colors.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Add a note for the venue (optional)',
                        style: GoogleFonts.dmSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    Icon(Icons.add_rounded, size: 18, color: accent),
                  ],
                ),
              ),
            )
          else
            TextField(
              controller: _noteController,
              maxLines: 3,
              minLines: 2,
              style: GoogleFonts.dmSans(
                fontSize: 14,
                color: colors.textPrimary,
              ),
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

          const SizedBox(height: 4),
          Text(
            [
              if (service.rules != null) service.rules!,
              'Nothing is charged now. The venue confirms your request.',
            ].join(' '),
            style: GoogleFonts.dmSans(
              fontSize: 12,
              height: 1.4,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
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

    final phoneError = _phoneProblem(_phoneController.text, required: true);
    final phone2Error = _showSecondPhone
        ? _phoneProblem(_phone2Controller.text, required: false)
        : null;
    if (phoneError != null || phone2Error != null) {
      setState(() {
        _phoneError = phoneError;
        _phone2Error = phone2Error;
      });
      AppToast.showWarning(context, 'Check your contact number.');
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

    // The booking API has no phone field, so the contact goes at the front
    // of the note where staff see it in the POS appointment.
    final phone = _phoneController.text.trim();
    final phone2 = _showSecondPhone ? _phone2Controller.text.trim() : '';
    final me = await ref
        .read(currentUserProvider.future)
        .catchError((_) => null);
    final noteParts = <String>[];
    if (me != null && me.name.trim().isNotEmpty) {
      noteParts.add('Customer: ${me.name.trim()}');
    }
    noteParts.add('Phone: $phone');
    if (phone2.isNotEmpty) noteParts.add('Alt phone: $phone2');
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
      productId: found.service.posProductId,
      variantId: _selectedVariant?.id,
      addonIds: [
        for (final a in found.service.addons)
          if (_selectedAddonIds.contains(a.id)) a.id,
      ],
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
      if (!_savedPhoneOnProfile) {
        // First number they've given us: keep it on their profile.
        _savedPhoneOnProfile = true;
        ref
            .read(authRepositoryProvider)
            .updateProfile(phone: phone)
            .then((_) => ref.invalidate(currentUserProvider))
            .catchError((_) {});
      }
      if (!mounted) return;
      setState(() => _loading = false);
      _showSuccess(found, created);
    } on BookingDeliveryException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      // Someone else got that time: refresh what is free so it drops off.
      if (e.slotTaken) ref.invalidate(bookingAvailabilityProvider);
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
              child: Icon(Icons.check_circle_rounded, size: 30, color: accent),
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
/// The poster at the top: the photo when the venue has one, the zone's own
/// colour and mark when it does not, with the name, how long and how much.
class _Hero extends StatelessWidget {
  final ServiceModel service;
  final ArcadeExperience? zone;
  final Color accent;
  final double? price;
  final String? durationText;

  /// How long one booking holds the room, from the venue's availability.
  final int? durationMinutes;
  final String? imageUrl;

  const _Hero({
    required this.service,
    required this.zone,
    required this.accent,
    this.price,
    this.durationText,
    this.durationMinutes,
    this.imageUrl,
  });

  /// "1 hr", "90 min": the length of a booking, said briefly.
  static String _length(int minutes) => minutes % 60 == 0
      ? '${minutes ~/ 60} hr'
      : minutes > 60
      ? '${minutes ~/ 60} hr ${minutes % 60} min'
      : '$minutes min';

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final effectivePrice = price ?? service.price;
    final hasPhoto = imageUrl != null && imageUrl!.trim().isNotEmpty;
    // On a photo the ink is always light, over a dark fade; on the plain
    // colour it follows the theme.
    final ink = hasPhoto ? Colors.white : colors.textPrimary;

    // "Select Slot" is the stand-in for a product with no stated length, so
    // the venue's own booking length is the better thing to say.
    final stated = durationText == null || durationText == 'Select Slot'
        ? null
        : durationText;
    final length =
        stated ??
        (durationMinutes != null && durationMinutes! > 0
            ? _length(durationMinutes!)
            : null);

    Widget chip(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: hasPhoto ? 0.45 : 0.0),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasPhoto
              ? Colors.white.withValues(alpha: 0.35)
              : accent.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: hasPhoto ? Colors.white : accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      clipBehavior: Clip.hardEdge,
      constraints: const BoxConstraints(minHeight: 150),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: 0.42), colors.card],
        ),
        boxShadow: colors.cardShadow,
      ),
      child: Stack(
        children: [
          if (hasPhoto)
            Positioned.fill(
              child: AppNetworkImage(
                url: imageUrl,
                fit: BoxFit.cover,
                fallback: const SizedBox.shrink(),
              ),
            ),
          if (hasPhoto)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.25),
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
              ),
            )
          else if (zone != null)
            // No photo: the zone's icon, large and faint, like poster art.
            Positioned(
              right: -14,
              top: -10,
              child: Icon(
                zone!.iconData,
                size: 130,
                color: accent.withValues(alpha: 0.16),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (zone != null) ...[
                  Row(
                    children: [
                      Icon(
                        zone!.iconData,
                        size: 15,
                        color: hasPhoto ? Colors.white : accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          zone!.name.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.dmSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                ] else
                  const SizedBox(height: 34),
                Text(
                  service.name,
                  style: GoogleFonts.outfit(
                    fontSize: 26,
                    height: 1.08,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (length != null) chip(Icons.schedule_rounded, length),
                    chip(
                      Icons.sell_rounded,
                      effectivePrice != null
                          ? AppConstants.formatPrice(effectivePrice)
                          : 'On request',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A numbered heading for one step of the booking, with an optional note on
/// the right.
class _StepHeader extends StatelessWidget {
  final int number;
  final String title;
  final String? hint;
  final Widget? trailing;
  final Color accent;

  const _StepHeader({
    required this.number,
    required this.title,
    required this.accent,
    this.hint,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ink = accent.computeLuminance() > 0.45
        ? const Color(0xFF0A0A0A)
        : Colors.white;
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          child: Text(
            '$number',
            style: GoogleFonts.outfit(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: colors.textPrimary,
            ),
          ),
        ),
        if (hint != null)
          Flexible(
            flex: 2,
            child: Text(
              hint!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
          ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _PeopleStepper extends StatelessWidget {
  final int value;
  final Color accent;
  final ValueChanged<int> onChanged;
  final bool compact;

  const _PeopleStepper({
    required this.value,
    required this.accent,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      height: compact ? 40 : 52,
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
        width: compact ? 36 : 40,
        height: compact ? 40 : 52,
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
/// The booking so far, laid out like the stub of a ticket.
class _Ticket extends StatelessWidget {
  final List<(String, String)> cells;
  const _Ticket({required this.cells});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0)
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: colors.borderSubtle,
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cells[i].$1,
                        style: GoogleFonts.dmSans(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          cells[i].$2,
                          maxLines: 1,
                          style: GoogleFonts.outfit(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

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
          _Ticket(
            cells: [
              (
                'DATE',
                day == null ? '-' : DateFormat('EEE, d MMM').format(day!),
              ),
              ('TIME', time == null ? '-' : time!.format(context)),
              ('GUESTS', '$people ${people == 1 ? 'person' : 'people'}'),
              if (effectivePrice != null)
                ('TOTAL', AppConstants.formatPrice(effectivePrice)),
            ],
          ),
          const SizedBox(height: 10),
          Opacity(
            // Stays tappable so the button can say what is missing.
            opacity: ready ? 1 : 0.55,
            child: PrimaryButton(
              label: 'Request booking',
              loading: loading,
              icon: const Icon(
                Icons.event_available_rounded,
                size: 17,
                color: Colors.white,
              ),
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
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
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
                color: selected
                    ? accent.withValues(alpha: 0.2)
                    : colors.borderSubtle,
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
              selected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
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

class _PhoneField extends StatelessWidget {
  const _PhoneField({
    required this.controller,
    required this.hint,
    required this.accent,
    required this.onChanged,
    this.error,
    this.onRemove,
  });

  final TextEditingController controller;
  final String hint;
  final String? error;
  final Color accent;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: w),
    );
    return TextField(
      controller: controller,
      keyboardType: TextInputType.phone,
      onChanged: (_) => onChanged(),
      style: GoogleFonts.dmSans(fontSize: 14, color: colors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.dmSans(fontSize: 13.5, color: colors.textMuted),
        errorText: error,
        filled: true,
        fillColor: colors.card,
        prefixIcon: Icon(
          Icons.phone_outlined,
          size: 20,
          color: colors.textMuted,
        ),
        suffixIcon: onRemove == null
            ? null
            : IconButton(
                tooltip: 'Remove',
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: colors.textMuted,
                ),
                onPressed: onRemove,
              ),
        contentPadding: const EdgeInsets.all(14),
        border: border(colors.border),
        enabledBorder: border(colors.border),
        focusedBorder: border(accent, 1.4),
        errorBorder: border(Colors.redAccent),
        focusedErrorBorder: border(Colors.redAccent, 1.4),
      ),
    );
  }
}
