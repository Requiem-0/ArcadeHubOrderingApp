// lib/core/models/service.dart
import '../../features/catalogue/data/product_model.dart';

class ServiceModel {
  final String id;
  final String experienceId;
  final String name;
  final String description;
  final double? price;
  final String? durationText;
  final String? rules;
  final bool isBookable;

  /// Photo shown on the Book tab or experience screen.
  final String? imageUrl;

  /// Underlying POS product ID when loaded from the Rebuzz catalog.
  final String? posProductId;

  /// Variants defined in the POS (e.g. 1 hour, 3 hours, overnight pass).
  final List<ProductVariant> variants;

  /// Addons defined in the POS (e.g. extra controllers, snack bucket).
  final List<ProductAddon> addons;

  const ServiceModel({
    required this.id,
    required this.experienceId,
    required this.name,
    required this.description,
    this.price,
    this.durationText,
    this.rules,
    this.isBookable = false,
    this.imageUrl,
    this.posProductId,
    this.variants = const [],
    this.addons = const [],
  });

  /// Factory to convert a live Rebuzz POS ProductModel into a bookable ServiceModel
  factory ServiceModel.fromPosProduct(
    ProductModel product, {
    required String experienceId,
    String? durationText,
    String? rules,
  }) {
    return ServiceModel(
      id: product.id,
      posProductId: product.id,
      experienceId: experienceId,
      name: product.name,
      description: product.description.isNotEmpty
          ? product.description
          : 'Bookable experience at Arcade Hub',
      price: product.price > 0 ? product.price : null,
      durationText: durationText ?? product.prepTime,
      rules: rules,
      isBookable: true,
      imageUrl: product.imageUrl,
      variants: product.variants,
      addons: product.addons,
    );
  }
}
