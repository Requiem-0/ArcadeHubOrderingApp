// lib/core/repositories/service_repository.dart
import 'dart:developer' as dev;
import 'dart:io' as io;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../brandkit/experiences.dart';
import '../brandkit/zone_features.dart';
import '../constants.dart';
import '../models/service.dart';
import 'pos_repository.dart';
import '../../features/catalogue/data/product_model.dart';

/// The photo a home-screen feature already uses. Stock placeholder until
/// real venue assets are provided.
String? _featurePhoto(String title) {
  for (final f in kZoneFeatures) {
    if (f.title.toLowerCase() == title.toLowerCase() ||
        title.toLowerCase().contains(f.title.toLowerCase())) {
      return f.imageUrl;
    }
  }
  return null;
}

bool _isTestEnvironment() {
  try {
    if (io.Platform.environment.containsKey('FLUTTER_TEST')) return true;
  } catch (_) {}
  try {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {}
  return false;
}

class ServiceRepository {
  final PosRepository? _posRepository;
  final bool fallbackToTemplates;

  ServiceRepository([
    this._posRepository,
    bool? fallbackToTemplates,
  ]) : fallbackToTemplates = fallbackToTemplates ?? _isTestEnvironment();

  /// Default venue templates with variants and addons. Used as immediate
  /// safety fallback and starter templates.
  static final List<ServiceModel> _defaultTemplates = [
    ServiceModel(
      id: 'srv-ps5',
      imageUrl: _featurePhoto('PS5 Gaming'),
      experienceId: 'playroom',
      name: 'PS5 Console Rental',
      description: 'Solo or multiplayer gaming on next-gen PS5 consoles with DualSense wireless controllers.',
      price: 2000.0,
      durationText: '9:00 PM → 9:00 AM',
      rules: 'Valid government/student ID required for console check-out. Late returns incur an hourly fee.',
      isBookable: true,
      variants: const [
        ProductVariant(id: 'v-ps5-1h', label: '1 Hour Quick Match', price: 500.0),
        ProductVariant(id: 'v-ps5-3h', label: '3 Hours Rush Pass', price: 1200.0),
        ProductVariant(id: 'v-ps5-on', label: 'Overnight Pass (9 PM → 9 AM)', price: 2000.0),
      ],
      addons: const [
        ProductAddon(id: 'a-ctrl', name: '+1 Extra DualSense Controller', price: 200.0, maxAvailable: 3),
        ProductAddon(id: 'a-vr2', name: 'PS VR2 Headset Add-on', price: 500.0, maxAvailable: 1),
        ProductAddon(id: 'a-snack', name: 'Gamer Combo (Fries & 2 Red Bulls)', price: 550.0, maxAvailable: 5),
      ],
    ),
    ServiceModel(
      id: 'srv-vr',
      imageUrl: _featurePhoto('Racing'),
      experienceId: 'playroom',
      name: 'VR Battle Arena',
      description: 'Fully immersive 360 virtual reality session with motion tracking and haptic gear.',
      price: 500.0,
      durationText: '30 mins',
      rules: 'Height limit 140cm+. Buffer for sanitization included.',
      isBookable: true,
      variants: const [
        ProductVariant(id: 'v-vr-30', label: '30 Mins VR Arena Match', price: 500.0),
        ProductVariant(id: 'v-vr-60', label: '60 Mins Extended Combat', price: 900.0),
      ],
      addons: const [
        ProductAddon(id: 'a-rec', name: 'High-Res Gameplay Recording (Video File)', price: 250.0, maxAvailable: 1),
      ],
    ),
    ServiceModel(
      id: 'srv-ps5-area51',
      imageUrl: _featurePhoto('PS5 Gaming'),
      experienceId: 'area51',
      name: 'VIP PS5 Station',
      description: 'Private PS5 gaming booth in the futuristic neon Area 51 lounge with 65-inch OLED display.',
      price: 2500.0,
      durationText: '9:00 PM → 9:00 AM',
      rules: 'Exclusive booth access. Suitable for up to 6 players.',
      isBookable: true,
      variants: const [
        ProductVariant(id: 'v-a51-3h', label: 'VIP 3-Hour Lounge Session', price: 1500.0),
        ProductVariant(id: 'v-a51-on', label: 'VIP Overnight Pass (9 PM → 9 AM)', price: 2500.0),
      ],
      addons: const [
        ProductAddon(id: 'a-a51-ctrls', name: '+2 Extra Controllers (4 Players total)', price: 400.0, maxAvailable: 2),
        ProductAddon(id: 'a-a51-platter', name: 'Area 51 VIP Snack & Mocktail Platter', price: 1800.0, maxAvailable: 3),
      ],
    ),
    ServiceModel(
      id: 'srv-party',
      imageUrl: _featurePhoto('Private Parties'),
      experienceId: 'partyroom',
      name: 'Private Room Booking',
      description: 'Exclusive use of the party room for celebrations, karaoke, movies, and birthday bashes.',
      durationText: 'Per Hour or Full Night',
      rules: 'Advance booking required. Minimum 2 hours session.',
      isBookable: true,
      price: 3000.0,
      variants: const [
        ProductVariant(id: 'v-pty-2h', label: '2 Hours Karaoke & Party', price: 3000.0),
        ProductVariant(id: 'v-pty-4h', label: '4 Hours Extended Bash', price: 5500.0),
        ProductVariant(id: 'v-pty-full', label: 'Full Evening Celebration (6 PM – 12 AM)', price: 8000.0),
      ],
      addons: const [
        ProductAddon(id: 'a-pty-decor', name: 'Balloon Arch & Birthday Theme Decor', price: 1500.0, maxAvailable: 1),
        ProductAddon(id: 'a-pty-food', name: 'Arcade Party Snack Platter (Serves 6-8)', price: 2200.0, maxAvailable: 4),
        ProductAddon(id: 'a-pty-dj', name: 'Sound System & Wireless Microphones Set', price: 1000.0, maxAvailable: 1),
      ],
    ),
  ];

  /// Whether a POS product is a bookable service or pass: a "Bookings" or
  /// "Services" category, or a `bookable` / `booking` tag.
  bool isBookableProduct(ProductModel p) => p.isBookable;

  /// The zone a POS product belongs to. A category (or tag) named after the
  /// zone decides it; only without one is it guessed from the wording.
  ///
  /// A `Book-<Zone>` category ("Book-Area51") is the reliable way: it makes the
  /// item bookable and names its zone in one category. The other routes are
  /// kept for items set up before that convention.
  String inferZone(ProductModel p) =>
      _namedZone([
        for (final c in p.allCategories)
          if (ProductModel.bookingZoneOf(c) case final zone?) zone,
      ]) ??
      _namedZone(p.allCategories) ??
      _namedZone(p.tags) ??
      _guessZone(p);

  static String? _namedZone(List<String> labels) {
    String plain(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    for (final label in labels) {
      for (final zone in kArcadeExperiences) {
        if (plain(label) == plain(zone.id) || plain(label) == plain(zone.name)) {
          return zone.id;
        }
      }
    }
    return null;
  }

  String _guessZone(ProductModel p) {
    final text = '${p.name} ${p.allCategories.join(' ')} ${p.tags.join(' ')} ${p.description}'.toLowerCase();
    if (text.contains('area 51') || text.contains('area51')) return 'area51';
    if (text.contains('party') || text.contains('karaoke') || text.contains('birthday')) return 'partyroom';
    if (text.contains('sports') || text.contains('bar') || text.contains('match')) return 'sportsbar';
    if (text.contains('rooftop') || text.contains('restro') || text.contains('terrace')) return 'rooftop';
    if (text.contains('easy') || text.contains('lounge')) return 'easyroom';
    return 'playroom';
  }

  /// What can be booked from a zone's page. With zone sorting off, that is
  /// everything, since no item can be tied to a zone.
  Future<List<ServiceModel>> getServicesForExperience(String experienceId) async {
    final all = await getAllServices();
    if (!AppConstants.groupBookingsByZone) return all;
    return [
      for (final s in all)
        if (s.experienceId.toLowerCase() == experienceId.toLowerCase()) s,
    ];
  }

  Future<List<ServiceModel>> getAllServices() async {
    final templates = fallbackToTemplates ? _defaultTemplates : <ServiceModel>[];

    if (_posRepository == null) {
      return templates;
    }

    try {
      final catalog = await _posRepository.getCatalog(businessId: AppConstants.activeBusinessId);
      final fromPos = [
        for (final p in catalog)
          if (isBookableProduct(p))
            ServiceModel.fromPosProduct(
              p,
              experienceId: inferZone(p),
              durationText: p.prepTime ?? 'Select Slot',
              rules: 'Subject to Arcade Hub venue rules & availability.',
            ),
      ];
      if (fromPos.isNotEmpty || !fallbackToTemplates) {
        return fromPos;
      }
    } catch (e) {
      dev.log('Could not load POS services catalog: $e', name: 'ServiceRepository');
    }

    return templates;
  }

  Future<ServiceModel?> getServiceById(String id) async {
    if (fallbackToTemplates) {
      for (final s in _defaultTemplates) {
        if (s.id == id) return s;
      }
    }

    // A POS product id is a 24-character hex string (MongoDB ObjectId).
    // If it doesn't match and wasn't in templates, it does not exist.
    if (!RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(id)) {
      return null;
    }

    if (_posRepository != null) {
      try {
        final product = await _posRepository.getProductById(id);
        if (isBookableProduct(product)) {
          final zone = inferZone(product);
          return ServiceModel.fromPosProduct(
            product,
            experienceId: zone,
            durationText: product.prepTime ?? 'Select Slot',
            rules: 'Subject to Arcade Hub venue rules & availability.',
          );
        }
      } catch (e) {
        dev.log('Error fetching service by ID from POS: $e', name: 'ServiceRepository');
      }
    }

    return null;
  }
}

final serviceRepositoryProvider = Provider<ServiceRepository>((ref) {
  final posRepo = ref.watch(posRepositoryProvider);
  return ServiceRepository(posRepo);
});

/// The service behind a booking link, with the zone it belongs to.
final serviceByIdProvider =
    FutureProvider.autoDispose.family<BookableService?, String>((ref, id) async {
  final service = await ref.read(serviceRepositoryProvider).getServiceById(id);
  if (service == null) return null;
  final zone = AppConstants.groupBookingsByZone
      ? kArcadeExperiences.firstWhere(
          (e) => e.id == service.experienceId,
          orElse: () => kArcadeExperiences.first,
        )
      : null;
  return BookableService(service: service, zone: zone);
});

/// A service paired with its zone, if it is sorted into one.
class BookableService {
  final ServiceModel service;
  final ArcadeExperience? zone;

  const BookableService({required this.service, required this.zone});
}

// Auto-disposed, so leaving a page forgets the list and the next visit asks the
// POS again. A photo or price changed there shows up without restarting the app.
final servicesProvider = FutureProvider.autoDispose.family<List<ServiceModel>, String>((ref, experienceId) async {
  return ref.read(serviceRepositoryProvider).getServicesForExperience(experienceId);
});

/// A zone and what can be booked in it. No zone when sorting is off.
class ZoneServices {
  final ArcadeExperience? zone;
  final List<ServiceModel> services;

  const ZoneServices({required this.zone, required this.services});
}

/// Everything bookable, grouped by zone or as one list.
final bookableServicesProvider =
    FutureProvider.autoDispose<List<ZoneServices>>((ref) async {
  final repo = ref.read(serviceRepositoryProvider);
  if (!AppConstants.groupBookingsByZone) {
    final services = [
      for (final s in await repo.getAllServices())
        if (s.isBookable) s,
    ];
    return [if (services.isNotEmpty) ZoneServices(zone: null, services: services)];
  }
  final found = await Future.wait(kArcadeExperiences.map((exp) async {
    final services = [
      for (final s in await repo.getServicesForExperience(exp.id))
        if (s.isBookable) s,
    ];
    return services.isEmpty ? null : ZoneServices(zone: exp, services: services);
  }));
  return found.nonNulls.toList();
});
