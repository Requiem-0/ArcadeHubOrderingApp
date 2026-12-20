// lib/features/home/widgets/offer_popup.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/brandkit/app_theme_colors.dart';
import 'offer_items.dart';

/// Ids of the offers the customer asked not to be shown again. Kept per offer,
/// so a new one still pops up.
const String dismissedOffersKey = 'arcade_hub_dismissed_offers';

/// Set once the pop-up has had its turn, so it shows once per launch.
final _popupHandledProvider = StateProvider<bool>((ref) => false);

/// Draws nothing. Placed on the home screen, it pops up the offer posters the
/// first time they arrive after the app is opened.
class OfferPopupGate extends ConsumerStatefulWidget {
  const OfferPopupGate({super.key});

  @override
  ConsumerState<OfferPopupGate> createState() => _OfferPopupGateState();
}

class _OfferPopupGateState extends ConsumerState<OfferPopupGate> {
  @override
  Widget build(BuildContext context) {
    final items = ref.watch(offerItemsProvider);
    if (items != null && !ref.read(_popupHandledProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _show(items));
    }
    return const SizedBox.shrink();
  }

  Future<void> _show(List<OfferItem> items) async {
    if (!mounted || ref.read(_popupHandledProvider)) return;
    // Not over something the customer has already opened.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    ref.read(_popupHandledProvider.notifier).state = true;

    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getStringList(dismissedOffersKey) ?? const [];
    final fresh = [
      for (final item in items)
        if (item.imageUrl != null && !dismissed.contains(item.id)) item,
    ];
    if (fresh.isEmpty || !mounted) return;

    // Held here, so it counts however the pop-up is closed.
    var never = false;
    final openMenu = await showDialog<bool>(
      context: context,
      builder: (_) => _OfferDialog(
        items: fresh,
        onNeverChanged: (value) => never = value,
      ),
    );

    if (never) {
      await prefs.setStringList(dismissedOffersKey, [
        ...dismissed,
        for (final item in fresh) item.id,
      ]);
    }
    if (openMenu == true && mounted) context.go('/food-menu');
  }
}

class _OfferDialog extends ConsumerStatefulWidget {
  final List<OfferItem> items;
  final ValueChanged<bool> onNeverChanged;

  const _OfferDialog({required this.items, required this.onNeverChanged});

  @override
  ConsumerState<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends ConsumerState<_OfferDialog> {
  int _index = 0;
  bool _never = false;

  void _setNever(bool value) {
    setState(() => _never = value);
    widget.onNeverChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final screen = MediaQuery.sizeOf(context);
    final item = widget.items[_index];

    // The pop-up takes the shape of the picture it is showing.
    final aspect = item.imageUrl == null
        ? defaultOfferAspect
        : ref.watch(offerAspectProvider(item.imageUrl!)).valueOrNull ??
            defaultOfferAspect;
    final maxWidth = math.min(screen.width - 48, 380.0);
    final maxHeight = screen.height * 0.62;
    final width = (maxHeight * aspect)
        .clamp(math.min<double>(260.0, maxWidth), maxWidth);
    final height = math.min<double>(width / aspect, maxHeight);

    return Dialog(
      backgroundColor: colors.card,
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: width,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: height,
                child: Stack(
                  children: [
                    PageView.builder(
                      itemCount: widget.items.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (context, i) => GestureDetector(
                        onTap: () => Navigator.pop(context, true),
                        child: OfferArtwork(item: widget.items[i]),
                      ),
                    ),
                    // On a dark disc so it reads over any poster.
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.6),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.items.length > 1) ...[
                const SizedBox(height: 6),
                OfferDots(count: widget.items.length, active: _index),
              ],
              // One line, edge to edge: the offer on the left, the opt-out on
              // the right.
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title == null
                            ? ''
                            : '${item.title} · ${item.badge}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => _setNever(!_never),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 16,
                              child: Transform.scale(
                                scale: 0.75,
                                child: Checkbox(
                                  value: _never,
                                  activeColor: colors.primaryRed,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (v) => _setNever(v ?? false),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "Don't show again",
                              style: GoogleFonts.dmSans(
                                fontSize: 10.5,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
