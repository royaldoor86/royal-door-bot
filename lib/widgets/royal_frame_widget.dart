import 'package:flutter/material.dart';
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

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // الطبقة الأولى: الصورة الشخصية (Avatar)
          // تملأ الدائرة بالكامل
          SizedBox(
            width: size,
            height: size,
            child: fillChild
                ? ClipOval(
                    child: FittedBox(fit: BoxFit.cover, child: child),
                  )
                : Center(child: child),
          ),

          // الطبقة الثانية: الإطار الملكي
          Positioned.fill(
            child: IgnorePointer(child: _buildFrameLayer()),
          ),
        ],
      ),
    );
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
