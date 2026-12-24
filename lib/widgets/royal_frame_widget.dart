import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:lottie/lottie.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/effects_store_media.dart';

class IDAnimatedIcon extends StatelessWidget {
  final double? width;
  final double? height;

  const IDAnimatedIcon({
    super.key,
    this.width = 24,
    this.height = 24,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/id.n/id.gif',
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
  }
}

/// مقاييس صورة الإطار المُحلَّلة: نسبة الفتحة الداخلية + مستطيل المحتوى
class FrameMetrics {
  final int w;
  final int h;
  final double? holeRatio;
  final double minX;
  final double minY;
  final double maxX;
  final double maxY;

  const FrameMetrics({
    required this.w,
    required this.h,
    required this.holeRatio,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
  });
}

class IDAnimatedText extends StatelessWidget {
  final String idValue;
  final TextStyle? style;
  final double iconSize;

  const IDAnimatedText({
    super.key,
    required this.idValue,
    this.style,
    this.iconSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    // تصميم احترافي للـ ID مع خلفية نيون مشرقة وصورة متحركة
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: idValue.length > 5 ? 20 : 16,
        vertical: idValue.length > 5 ? 10 : 8,
      ),
      decoration: BoxDecoration(
        // خلفية نيون مشرقة ومظلمة
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0A0A0A), // أسود داكن
            Color(0xFF1A0A2E), // بنفسجي داكن
            Color(0xFF2D1B4E), // أرجواني داكن
            Color(0xFF1A0A2E), // بنفسجي داكن
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFFF4081).withValues(alpha: 0.8), // وردي مشرق
          width: 2,
        ),
        boxShadow: [
          // ظل خارجي مشرق
          BoxShadow(
            color: const Color(0xFFFF4081).withValues(alpha: 0.6),
            blurRadius: 25,
            spreadRadius: 3,
          ),
          BoxShadow(
            color: const Color(0xFF7B1FA2).withValues(alpha: 0.4),
            blurRadius: 20,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.3),
            blurRadius: 15,
            spreadRadius: 1,
          ),
          // ظل داخلي لإعطاء تأثير الإضاءة
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.1),
            blurRadius: 5,
            spreadRadius: 0,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Stack(
        children: [
          // طبقة الإضاءة المتوهجة
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.05),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          // المحتوى: الـ ID + الصورة المتحركة (من الجهة اليمنى)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // الـ ID مع ظلال نيون
              Text(
                idValue,
                style: style?.copyWith(
                  fontSize: (style?.fontSize ?? 14) * 1.4,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 1.5,
                  shadows: [
                    // ظل وردي مشرق
                    Shadow(
                      color: const Color(0xFFFF4081).withValues(alpha: 1.0),
                      blurRadius: 15,
                      offset: const Offset(0, 0),
                    ),
                    // ظل سماوي مشرق
                    Shadow(
                      color: const Color(0xFF7B1FA2).withValues(alpha: 0.9),
                      blurRadius: 20,
                      offset: const Offset(0, 0),
                    ),
                    // ظل سماوي مشرق كبير
                    Shadow(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.8),
                      blurRadius: 25,
                      offset: const Offset(0, 0),
                    ),
                    // ظل أبيض للإشراق
                    Shadow(
                      color: Colors.white.withValues(alpha: 0.8),
                      blurRadius: 10,
                      offset: const Offset(0, 0),
                    ),
                    // ظل أرجواني
                    Shadow(
                      color: const Color(0xFF7B1FA2).withValues(alpha: 0.7),
                      blurRadius: 12,
                      offset: const Offset(0, 0),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // الصورة المتحركة ID (بدون دائرة - مباشرة بجانب الـ ID)
              Image.asset(
                'assets/id.n/id.gif',
                width: 32,
                height: 32,
                fit: BoxFit.contain,
              ),
            ],
          ),
        ],
      ),
    );
  }

}

class RoyalFrameWidget extends StatelessWidget {
  final String? frameUrl;
  final Widget child;
  final double size;
  final String? effectId;
  final int? effectVersion;
  final String effectKind;
  final bool fillChild;

  const RoyalFrameWidget({
    super.key,
    this.frameUrl,
    required this.child,
    this.size = 180,
    this.effectId,
    this.effectVersion,
    this.effectKind = 'frame',
    this.fillChild = true,
  });

  @override
  Widget build(BuildContext context) {
    if (frameUrl == null || frameUrl!.isEmpty) {
      return SizedBox(width: size, height: size, child: Center(child: child));
    }

    final bool isRaster = isRasterFrameUrl(frameUrl!);
    final Future<FrameMetrics?>? metricsFuture =
        isRaster ? metricsFor(frameUrl!) : null;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // الطبقة الأولى: الصورة الشخصية (Avatar)
          // تُقاس على الفتحة الشفافة داخل الإطار بحيث تلتف حول الصورة بالأطراف
          _buildAvatarLayer(metricsFuture),

          // الطبقة الثانية: الإطار الملكي
          Positioned.fill(
            child: IgnorePointer(child: _buildFrameLayer()),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarLayer(Future<FrameMetrics?>? metricsFuture) {
    Widget fallback() => Center(
          child: fillChild
              ? ClipOval(child: child)
              : child,
        );

    if (metricsFuture == null) return fallback();

    return FutureBuilder<FrameMetrics?>(
      future: metricsFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Center(child: child);
        }
        final double? ratio = snap.data?.holeRatio;
        if (ratio == null) return fallback();
        // تكبير طفيف (8%) أكبر من الفتحة ليختفي طرف الصورة تحت إطار الإطار
        // فيبدو الإطار ملتصقاً بحافة الصورة بدون فراغات
        final double d = math.min(size * ratio * 1.08, size * 0.98);
        return SizedBox(
          width: d,
          height: d,
          child: ClipOval(
            child: FittedBox(fit: BoxFit.cover, child: child),
          ),
        );
      },
    );
  }

  static bool isRasterFrameUrl(String url) {
    final String clean = url.toLowerCase().split('?').first;
    return !(clean.endsWith('.json') || clean.endsWith('.svg'));
  }

  static final Map<String, Future<FrameMetrics?>> _metricsCache = {};

  static Future<FrameMetrics?> metricsFor(String url) {
    return _metricsCache.putIfAbsent(url, () => _analyzeFrameImage(url));
  }

  /// توافقية: نسبة الفتحة فقط (تُستخدم من RoyalAnimatedFrame)
  static Future<double?> holeRatioFor(String url) {
    return metricsFor(url).then((m) => m?.holeRatio);
  }

  /// يقرأ صورة الإطار ويقيس: نسبة الفتحة الشفافة الداخلية + مستطيل المحتوى
  /// غير الشفاف (لضبط الحجم البصري للإطار بين الصور مختلفة الهوامش).
  /// تُرجع null إذا تعذر القياس.
  static Future<FrameMetrics?> _analyzeFrameImage(String url) async {
    try {
      final Uint8List bytes;
      final uri = Uri.tryParse(url);
      if (uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty) {
        final HttpClient client = HttpClient();
        try {
          final HttpClientRequest req = await client.getUrl(uri);
          final HttpClientResponse res = await req.close();
          if (res.statusCode != 200) return null;
          final BytesBuilder builder = BytesBuilder(copy: false);
          await for (final chunk in res) {
            builder.add(chunk);
          }
          bytes = builder.takeBytes();
        } finally {
          client.close(force: true);
        }
      } else {
        final data = await rootBundle.load(url);
        bytes =
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      }
      if (bytes.isEmpty) return null;

      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo frame = await codec.getNextFrame();
      final ui.Image image = frame.image;
      final int w = image.width;
      final int h = image.height;
      final ByteData? raw =
          await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      codec.dispose();
      if (raw == null || w <= 0 || h <= 0) return null;

      final Uint8List px = raw.buffer.asUint8List();
      final int cx = w ~/ 2;
      final int cy = h ~/ 2;

      int runHorizontal = 0;
      int bestHorizontal = 0;
      for (int x = 0; x < w; x++) {
        final int a = px[((cy * w + x) * 4) + 3];
        if (a < 48) {
          runHorizontal++;
          if (runHorizontal > bestHorizontal) bestHorizontal = runHorizontal;
        } else {
          runHorizontal = 0;
        }
      }

      int runVertical = 0;
      int bestVertical = 0;
      for (int y = 0; y < h; y++) {
        final int a = px[((y * w + cx) * 4) + 3];
        if (a < 48) {
          runVertical++;
          if (runVertical > bestVertical) bestVertical = runVertical;
        } else {
          runVertical = 0;
        }
      }

      double? holeRatio;
      if (bestHorizontal > 0 && bestVertical > 0) {
        // نأخذ البُعد الأكبر للفتحة: الصورة تغطي الفتحة بالكامل ويخفيها
        // الإطار من الأطراف الزائدة (الفتحة البيضاوية لا تناسب دائرة كاملة).
        final double ratio = math.max(
            bestHorizontal / w, bestVertical / h);
        if (ratio >= 0.15 && ratio <= 0.98) holeRatio = ratio;
      }

      // مستطيل المحتوى غير الشفاف — بأخذ عينات كل ~ بكسل لضمان سرعة التحليل
      final int stepX = math.max(1, w ~/ 256);
      final int stepY = math.max(1, h ~/ 256);
      int minX = w, maxX = -1, minY = h, maxY = -1;
      for (int y = 0; y < h; y += stepY) {
        final int rowBase = y * w * 4;
        for (int x = 0; x < w; x += stepX) {
          if (px[rowBase + x * 4 + 3] >= 40) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
      }
      if (maxX < 0) return null;

      return FrameMetrics(
        w: w,
        h: h,
        holeRatio: holeRatio,
        minX: minX.toDouble(),
        minY: minY.toDouble(),
        maxX: maxX.toDouble(),
        maxY: maxY.toDouble(),
      );
    } catch (_) {
      return null;
    }
  }

  Widget _buildFrameLayer() {
    if (effectId != null && effectId!.isNotEmpty) {
      return EffectsStoreMedia(
        effectId: effectId,
        effectVersion: effectVersion,
        kind: effectKind,
        fallbackImageUrl: frameUrl ?? '',
        fit: BoxFit.contain,
        animate: true,
        waitForDownload: true,
        placeholder: const SizedBox.shrink(),
        errorWidget: const SizedBox.shrink(),
      );
    }

    final String url = frameUrl!.toLowerCase().split('?').first;
    final bool isLottie = url.endsWith('.json');
    final bool isSvg = url.endsWith('.svg');
    final bool isLocal = !url.startsWith('http');
    final bool isValidRemote =
        !isLocal && Uri.tryParse(frameUrl!)?.host.isNotEmpty == true;

    if (isLottie) {
      return isLocal
          ? Lottie.asset(frameUrl!, fit: BoxFit.contain, animate: true, repeat: true)
          : (isValidRemote
              ? Lottie.network(frameUrl!,
                  fit: BoxFit.contain, animate: true, repeat: true)
              : const SizedBox.shrink());
    }
    if (isSvg) {
      return isLocal
          ? SvgPicture.asset(frameUrl!, fit: BoxFit.contain)
          : (isValidRemote
              ? SvgPicture.network(frameUrl!, fit: BoxFit.contain)
              : const SizedBox.shrink());
    }
    return isLocal
        ? Image.asset(frameUrl!, fit: BoxFit.contain)
        : (isValidRemote
            ? SmartCachedImage(
                imageUrl: frameUrl!,
                fit: BoxFit.contain,
                placeholder: (context, url) => const SizedBox.shrink(),
                errorWidget: (context, url, error) => const SizedBox.shrink(),
              )
            : const SizedBox.shrink());
  }
}
