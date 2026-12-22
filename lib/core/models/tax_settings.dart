// lib/core/models/tax_settings.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants.dart';
import '../network/api_client.dart';

/// The venue's tax rules, as the POS holds them
/// (`GET /api/businesses/{id}/tax/getall`, no login needed).
class TaxSettings {
  /// Combined rate of the enabled taxes, as a fraction (0.13 for 13%).
  final double rate;

  /// Tax is already in the prices, rather than added on top.
  final bool inclusive;

  /// Whether add-ons are taxed too. Off at this venue.
  final bool taxesAddons;

  const TaxSettings({
    required this.rate,
    this.inclusive = false,
    this.taxesAddons = false,
  });

  /// What the venue uses today, for when the POS cannot be reached.
  static const fallback = TaxSettings(rate: AppConstants.vatRate);

  /// Reads the `data.tax[0]` document, tolerating a missing or empty one.
  factory TaxSettings.fromJson(dynamic json) {
    final data = json is Map ? (json['data'] ?? json) : null;
    final list = data is Map ? data['tax'] : null;
    if (list is! List || list.isEmpty || list.first is! Map) return fallback;
    final doc = list.first as Map;

    var percent = 0.0;
    final taxes = doc['taxes'];
    if (taxes is List) {
      for (final t in taxes) {
        if (t is Map && t['isEnabled'] != false) {
          percent += (t['rate'] as num?)?.toDouble() ?? 0.0;
        }
      }
    }
    final settings = doc['taxSettings'];
    return TaxSettings(
      rate: percent / 100,
      inclusive: settings is Map && settings['mode'] == 'inclusive',
      taxesAddons: settings is Map && settings['isAddonTaxEnabled'] == true,
    );
  }
}

final taxSettingsProvider = FutureProvider<TaxSettings>((ref) async {
  try {
    final response = await ref
        .read(apiClientProvider)
        .get('/businesses/${AppConstants.activeBusinessId}/tax/getall');
    return TaxSettings.fromJson(response);
  } catch (_) {
    return TaxSettings.fallback;
  }
});
