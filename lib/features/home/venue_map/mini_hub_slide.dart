// lib/features/home/venue_map/mini_hub_slide.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/brandkit/app_theme_colors.dart';

const double _kMiniLat = 28.2122384;
const double _kMiniLon = 83.9602322;

/// Second slide of the "Find us" card: where the Mini Arcade Hub is (Meerkat
/// Park, Lakeside), the same kind of 3D map as the Arcade Hub's, and its
/// details underneath.
class MiniHubSlide extends StatelessWidget {
  /// The drawn map of the park and the building, supplied by the map code.
  final Widget map;

  const MiniHubSlide({super.key, required this.map});

  Future<void> _openDirections() => launchUrl(
    Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$_kMiniLat,$_kMiniLon',
    ),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              decoration: BoxDecoration(
                color: colors.isDark
                    ? const Color(0xFF141416)
                    : const Color(0xFFE2E7EE),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.border),
              ),
              child: map,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mini Arcade Hub',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Meerkat Park',
                          style: GoogleFonts.dmSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: colors.primaryRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Material(
                    color: colors.primaryRed,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: _openDirections,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.near_me_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Directions',
                              style: GoogleFonts.dmSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final item in _kGames) _chip(colors, item)],
              ),
              const SizedBox(height: 14),
              _line(
                colors,
                Icons.location_on_outlined,
                'Lakeside, Pokhara. Street No. 17',
              ),
              const SizedBox(height: 8),
              _line(colors, Icons.layers_outlined, 'Main level, New Road'),
              const SizedBox(height: 8),
              _line(
                colors,
                Icons.alternate_email_rounded,
                'instagram.com/mini_arcade_hub',
                onTap: _openInstagram,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _kGames = [
    'PS5',
    'Simulators',
    'Pool',
    'Table Tennis',
    'Air Hockey',
  ];

  Future<void> _openInstagram() => launchUrl(
    Uri.parse('https://www.instagram.com/mini_arcade_hub/'),
    mode: LaunchMode.externalApplication,
  );

  Widget _chip(AppThemeColors colors, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.primaryRed.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.primaryRed.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.textPrimary,
        ),
      ),
    );
  }

  Widget _line(
    AppThemeColors colors,
    IconData icon,
    String text, {
    VoidCallback? onTap,
  }) {
    final row = Row(
      children: [
        Icon(icon, size: 16, color: colors.textMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.dmSans(
              fontSize: 12.5,
              fontWeight: onTap == null ? FontWeight.w500 : FontWeight.w700,
              color: onTap == null ? colors.textSecondary : colors.primaryRed,
            ),
          ),
        ),
      ],
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
