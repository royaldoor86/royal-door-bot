import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/storage_service.dart';

/// computes decode size (physical px) for an image shown in [constraints].
/// Caps at 1080px to bound memory; falls back when constraints are unbounded.
({int? width, int? height}) _decodeSize(
    BoxConstraints constraints, double dpr, double? explicitW, double? explicitH) {
  bool fin(double? v) => v != null && v.isFinite;
  double w = fin(explicitW)
      ? explicitW!
      : (constraints.hasBoundedWidth && constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : 600);
  double h = fin(explicitH)
      ? explicitH!
      : (constraints.hasBoundedHeight && constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : 600);
  int px(double v) => (v * dpr).round().clamp(64, 1080);
  return (width: px(w), height: px(h));
}

///_drop-in replacement for [CachedNetworkImage] that auto-sizes the decoded
/// bitmap to the on-screen size × devicePixelRatio (capped). Prevents decoding
/// multi-megapixel images for thumbnails — the main cause of scroll/open jank.
class SmartCachedImage extends StatelessWidget {
  const SmartCachedImage({
    super.key,
    required this.imageUrl,
    this.fit,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
    this.fadeInDuration,
    this.fadeOutDuration,
    this.memCacheWidth,
    this.memCacheHeight,
    this.imageBuilder,
    this.alignment = Alignment.center,
    this.color,
    this.filterQuality = FilterQuality.low,
  });

  final String imageUrl;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;
  final Duration? fadeInDuration;
  final Duration? fadeOutDuration;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final ImageWidgetBuilder? imageBuilder;
  final Alignment alignment;
  final Color? color;
  final FilterQuality filterQuality;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // Some docs store gs:// paths or bare Storage paths instead of download
    // URLs — resolve them asynchronously before hitting the network.
    final needsResolve =
        imageUrl.isNotEmpty &&
        !imageUrl.startsWith('http://') &&
        !imageUrl.startsWith('https://');
    if (needsResolve) {
      return FutureBuilder<String>(
        future: StorageService.resolveMediaUrl(imageUrl),
        builder: (context, snap) {
          final url = snap.data;
          if (url == null) {
            return placeholder?.call(context, imageUrl) ??
                const SizedBox.shrink();
          }
          return _buildImage(context, dpr, url);
        },
      );
    }
    return _buildImage(context, dpr, imageUrl);
  }

  Widget _buildImage(BuildContext context, double dpr, String url) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = _decodeSize(constraints, dpr, width, height);
      return CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        width: width,
        height: height,
        placeholder: placeholder,
        errorWidget: errorWidget,
        fadeInDuration: fadeInDuration ?? const Duration(milliseconds: 200),
        fadeOutDuration: fadeOutDuration ?? const Duration(milliseconds: 100),
        memCacheWidth: memCacheWidth ?? size.width,
        memCacheHeight: memCacheHeight ?? size.height,
        imageBuilder: imageBuilder,
        alignment: alignment,
        color: color,
        filterQuality: filterQuality,
      );
    });
  }
}

/// Drop-in replacement for `Image.network(...)` with automatic decode sizing.
class SmartNetworkImage extends StatelessWidget {
  const SmartNetworkImage(
    this.src, {
    super.key,
    this.fit,
    this.errorBuilder,
    this.width,
    this.height,
    this.loadingBuilder,
    this.alignment = Alignment.center,
    this.color,
    this.opacity = const AlwaysStoppedAnimation<double>(1.0),
    this.colorBlendMode,
    this.filterQuality = FilterQuality.low,
    this.gaplessPlayback = false,
    this.scale = 1.0,
  });

  final String src;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;
  final double? width;
  final double? height;
  final ImageLoadingBuilder? loadingBuilder;
  final AlignmentGeometry alignment;
  final Color? color;
  final Animation<double>? opacity;
  final BlendMode? colorBlendMode;
  final FilterQuality filterQuality;
  final bool gaplessPlayback;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, constraints) {
      final size = _decodeSize(constraints, dpr, width, height);
      return Image.network(
        src,
        scale: scale,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        color: color,
        opacity: opacity,
        colorBlendMode: colorBlendMode,
        filterQuality: filterQuality,
        gaplessPlayback: gaplessPlayback,
        cacheWidth: size.width,
        cacheHeight: size.height,
        errorBuilder: errorBuilder,
        loadingBuilder: loadingBuilder,
      );
    });
  }
}
