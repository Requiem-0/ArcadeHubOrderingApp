// lib/features/home/widgets/offer_items.dart
// One shape for everything shown as an offer, and the artwork widget shared by
// the home carousel and the pop-up.
import 'dart:async';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/brandkit/app_colors.dart';
import '../../../core/brandkit/app_theme_colors.dart';
import '../../../core/constants.dart';
import '../../../core/models/promotion.dart';
import '../../../core/repositories/promotion_repository.dart';
import '../../../shared/widgets/app_network_image.dart';

/// A POS offer, or a promo poster uploaded by the admin.
class OfferItem {
  final String id;
  final String? imageUrl;

  /// Null for a poster, which says everything itself.
  final String? title;
  final String? badge;
  final String? detail;

  const OfferItem({
    required this.id,
    this.imageUrl,
    this.title,
    this.badge,
    this.detail,
  });

  factory OfferItem.fromOffer(LiveOffer offer) => OfferItem(
        id: offer.id,
        imageUrl: offer.imageUrl,
        title: offer.name,
        badge: offer.badgeLabel,
        detail: _detailFor(offer),
      );

  factory OfferItem.fromBanner(PromoBanner banner) =>
      OfferItem(id: banner.id, imageUrl: banner.imageUrl);

  static String _detailFor(LiveOffer offer) {
    final code = offer.code;
    final terms = [
      if (code != null) 'Use code $code',
      if (offer.minSpend > 0)
        'On orders over ${AppConstants.formatPrice(offer.minSpend)}',
    ];
    if (terms.isNotEmpty) return terms.join(' · ');
    if (offer.description.isNotEmpty) return offer.description;
    return offer.isWholeBill
        ? 'Applies to whole bill'
        : 'Applies to selected items';
  }
}

/// Offers first, then posters. Null until both lists have answered.
final offerItemsProvider = Provider<List<OfferItem>?>((ref) {
  final offers = ref.watch(liveOffersProvider);
  final banners = ref.watch(promoBannersProvider);
  if (offers.isLoading || banners.isLoading) return null;
  return [
    for (final o in offers.valueOrNull ?? const <LiveOffer>[])
      OfferItem.fromOffer(o),
    for (final b in banners.valueOrNull ?? const <PromoBanner>[])
      OfferItem.fromBanner(b),
  ];
});

/// Width over height of a picture, read from the file itself so each offer can
/// be laid out in its own shape. A tall poster is assumed until it is known.
const double defaultOfferAspect = 3 / 4;

final offerAspectProvider =
    FutureProvider.family<double, String>((ref, url) async {
  final found = Completer<double>();
  final stream =
      CachedNetworkImageProvider(url).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (info, _) {
      if (!found.isCompleted) {
        found.complete(info.image.width / info.image.height);
      }
      info.dispose();
    },
    onError: (_, _) {
      if (!found.isCompleted) found.complete(defaultOfferAspect);
    },
  );
  stream.addListener(listener);
  ref.onDispose(() => stream.removeListener(listener));
  return found.future;
});

/// The offer's picture, always shown whole. Its box is normally cut to the
/// picture's shape; a blurred copy fills any space left when it cannot be.
class OfferArtwork extends StatelessWidget {
  final OfferItem item;

  const OfferArtwork({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    if (item.imageUrl == null) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primaryRed, AppColors.deepRed],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                item.badge ?? 'OFFER',
                style: GoogleFonts.outfit(
                  fontSize: 48,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ColoredBox(
      color: colors.cardElevated,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: AppNetworkImage(
              url: item.imageUrl,
              fit: BoxFit.cover,
              fallback: const SizedBox.shrink(),
            ),
          ),
          AppNetworkImage(url: item.imageUrl, fit: BoxFit.contain),
        ],
      ),
    );
  }
}

/// The dots under a set of offers.
class OfferDots extends StatelessWidget {
  final int count;
  final int active;

  const OfferDots({super.key, required this.count, required this.active});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == active ? 22 : 6,
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: i == active
                ? colors.primaryRed
                : colors.border.withValues(alpha: 0.7),
          ),
        );
      }),
    );
  }
}
