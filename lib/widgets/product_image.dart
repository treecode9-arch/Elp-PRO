import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// A unified, reusable widget for displaying a product photo.
///
/// Handles all edge cases consistently across the app:
/// - Valid URL + successful load → cached image
/// - Loading in progress → small discreet spinner on a neutral background
/// - Null/empty URL OR load error → clean placeholder (product icon on light grey)
///
/// This widget replaces ad-hoc `Image.network` / `CachedNetworkImage` usages
/// for product images across screens (vitrine, commande detail/edit,
/// livreur stock, gestionnaire stock dashboard, finances, etc.).
class ProductImage extends StatelessWidget {
  /// The remote URL of the product photo. May be null or empty.
  final String? imageUrl;

  /// Fixed width of the image. If null, expands to parent constraints.
  final double? width;

  /// Fixed height of the image. If null, expands to parent constraints.
  final double? height;

  /// Optional border radius applied via `ClipRRect`.
  final BorderRadius? borderRadius;

  /// How the image should be inscribed into its box. Defaults to `BoxFit.cover`.
  final BoxFit fit;

  const ProductImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.borderRadius,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    final Widget content = (imageUrl == null || imageUrl!.isEmpty)
        ? _buildPlaceholder()
        : CachedNetworkImage(
            imageUrl: imageUrl!,
            width: width,
            height: height,
            fit: fit,
            placeholder: (context, url) => _buildLoading(),
            errorWidget: (context, url, error) => _buildPlaceholder(),
          );

    final Widget sized = SizedBox(
      width: width,
      height: height,
      child: content,
    );

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: sized,
      );
    }
    return sized;
  }

  /// Loading state: small discreet spinner on a neutral background.
  Widget _buildLoading() {
    return Container(
      width: width,
      height: height,
      color: Colors.grey[200],
      alignment: Alignment.center,
      child: const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
        ),
      ),
    );
  }

  /// Placeholder: product icon centered on a light grey background.
  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      color: Colors.grey[200],
      alignment: Alignment.center,
      child: Icon(
        Icons.inventory_2_outlined,
        color: Colors.grey[500],
        size: _iconSize,
      ),
    );
  }

  /// Scales the icon to roughly 40% of the smaller dimension, with sensible bounds.
  double get _iconSize {
    final double? smaller = (width != null && height != null)
        ? (width! < height! ? width! : height!)
        : (width ?? height);
    if (smaller == null) return 28;
    final scaled = smaller * 0.4;
    if (scaled < 16) return 16;
    if (scaled > 48) return 48;
    return scaled;
  }
}
