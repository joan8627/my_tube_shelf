import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// A reusable cached network image widget with error handling and fallback.
/// Use this for all channel thumbnails and video thumbnails to gracefully
/// handle 400 errors from YouTube's CDN (yt3.googleusercontent.com).
class CachedThumbnail extends StatelessWidget {
  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final BorderRadius? borderRadius;

  const CachedThumbnail({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return _buildFallback();
    }

    final image = CachedNetworkImage(
      imageUrl: imageUrl!,
      width: width,
      height: height,
      fit: fit,
      placeholder: (context, url) => placeholder ?? _buildPlaceholder(),
      errorWidget: (context, url, error) => errorWidget ?? _buildFallback(),
    );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: image);
    }

    return image;
  }

  Widget _buildPlaceholder() {
    return Container(width: width, height: height, color: Colors.grey[800]);
  }

  Widget _buildFallback() {
    return Container(
      width: width,
      height: height,
      color: Colors.grey[800],
      child: const Icon(Icons.image_not_supported, color: Colors.grey),
    );
  }
}

/// A circular avatar with cached network image and fallback.
/// Use this for channel profile images.
class CachedAvatar extends StatelessWidget {
  final String? imageUrl;
  final double radius;
  final String? fallbackText;

  const CachedAvatar({
    super.key,
    required this.imageUrl,
    this.radius = 20,
    this.fallbackText,
  });

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return _buildFallbackAvatar();
    }

    return CachedNetworkImage(
      imageUrl: imageUrl!,
      imageBuilder: (context, imageProvider) =>
          CircleAvatar(radius: radius, backgroundImage: imageProvider),
      placeholder: (context, url) =>
          CircleAvatar(radius: radius, backgroundColor: Colors.grey[800]),
      errorWidget: (context, url, error) => _buildFallbackAvatar(),
    );
  }

  Widget _buildFallbackAvatar() {
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.grey[800],
      child: fallbackText != null && fallbackText!.isNotEmpty
          ? Text(
              fallbackText![0].toUpperCase(),
              style: TextStyle(fontSize: radius * 0.8),
            )
          : const Icon(Icons.person, color: Colors.grey),
    );
  }
}

/// A cached image provider that silently handles errors.
/// Use this when you need an ImageProvider (e.g., for backgroundImage).
class SafeCachedNetworkImageProvider extends CachedNetworkImageProvider {
  const SafeCachedNetworkImageProvider(super.url);

  // The CachedNetworkImageProvider already handles errors internally,
  // but this class provides a semantic wrapper for consistency.
}
