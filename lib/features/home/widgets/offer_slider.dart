// lib/features/home/widgets/offer_slider.dart
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/brandkit/app_breakpoints.dart';
import '../../../core/brandkit/app_spacing.dart';
import '../../../core/brandkit/app_theme_colors.dart';
import 'offer_items.dart';

/// The home screen's offers: `GET /api/offers` and `GET /api/promo-images`
/// in one carousel, led by the artwork.
class OfferSlider extends ConsumerStatefulWidget {
  const OfferSlider({super.key});

  @override
  ConsumerState<OfferSlider> createState() => _OfferSliderState();
}

class _OfferSliderState extends ConsumerState<OfferSlider> {
  /// The section is this tall whatever the pictures are shaped like; only the
  /// widths inside it differ.
  static const double _artworkHeight = 300;

  /// Narrower than this and the text underneath has no room.
  static const double _minWidth = 160;

  static const double _gap = 12;

  final _controller = ScrollController();

  /// Where each card starts when scrolled to, filled in by the last layout.
  List<double> _starts = const [];
  int _index = 0;
  Timer? _autoSlideTimer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_trackIndex);
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients || _starts.length <= 1) return;
      final end = _controller.position.maxScrollExtent;
      if (end <= 0) return;
      final atEnd = _controller.offset >= end - 1;
      final next = atEnd ? 0 : (_index + 1) % _starts.length;
      _controller.animateTo(
        math.min(_starts[next], end),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// The card nearest the left edge, or the last one once the row runs out.
  void _trackIndex() {
    if (_starts.isEmpty) return;
    var nearest = 0;
    if (_controller.offset >= _controller.position.maxScrollExtent - 1) {
      nearest = _starts.length - 1;
    } else {
      for (var i = 1; i < _starts.length; i++) {
        if ((_starts[i] - _controller.offset).abs() <
            (_starts[nearest] - _controller.offset).abs()) {
          nearest = i;
        }
      }
    }
    if (nearest != _index) setState(() => _index = nearest);
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(offerItemsProvider) ?? const <OfferItem>[];
    if (items.isEmpty) return const SizedBox.shrink();

    final colors = context.appColors;
    final gutter = context.gutter;
    final hasCaptions = items.any((i) => i.title != null);
    final captionHeight =
        hasCaptions ? MediaQuery.textScalerOf(context).scale(52) : 0.0;
    final aspects = [
      for (final item in items)
        item.imageUrl == null
            ? defaultOfferAspect
            : ref.watch(offerAspectProvider(item.imageUrl!)).valueOrNull ??
                defaultOfferAspect,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSpacing.gapV24,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Text(
            'Offers',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: colors.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth - gutter * 2;
            final cards = <Widget>[];
            final starts = <double>[];
            var start = 0.0;

            for (var i = 0; i < items.length; i++) {
              // Full height at its own shape; a picture too wide for the
              // screen is made shorter instead, never cropped.
              final width = (_artworkHeight * aspects[i])
                  .clamp(math.min<double>(_minWidth, maxWidth), maxWidth);
              final height = math.min<double>(width / aspects[i], _artworkHeight);
              starts.add(start);
              start += width + _gap;
              cards.add(
                SizedBox(
                  width: width,
                  child: _OfferCard(item: items[i], artworkHeight: height),
                ),
              );
            }
            _starts = starts;

            return SizedBox(
              height: _artworkHeight + captionHeight,
              child: cards.length == 1
                  ? Center(child: cards.first)
                  : ListView.separated(
                      controller: _controller,
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      itemCount: cards.length,
                      separatorBuilder: (_, _) => const SizedBox(width: _gap),
                      itemBuilder: (_, i) => Center(child: cards[i]),
                    ),
            );
          },
        ),
        if (items.length > 1) ...[
          const SizedBox(height: 10),
          OfferDots(count: items.length, active: _index),
        ],
      ],
    );
  }
}

/// The picture, with its text sitting on the page underneath rather than in a
/// box of its own.
class _OfferCard extends StatelessWidget {
  final OfferItem item;
  final double artworkHeight;

  const _OfferCard({required this.item, required this.artworkHeight});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.go('/food-menu'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: artworkHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: OfferArtwork(item: item),
            ),
          ),
          if (item.title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        if (item.detail != null)
                          Text(
                            item.detail!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 11,
                              height: 1.3,
                              color: colors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Without a picture the artwork is the badge already.
                  if (item.imageUrl != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      item.badge!,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w900,
                        color: colors.primaryRed,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
