import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/royal_frame_widget.dart';

class RoyalAnimatedFrame extends StatefulWidget {
  final Widget child; // الصورة الشخصية
  final String frameUrl;
  final double size;
  final bool fillChild;

  const RoyalAnimatedFrame({
    super.key,
    required this.child,
    required this.frameUrl,
    this.size = 100,
    this.fillChild = true,
  });

  @override
  State<RoyalAnimatedFrame> createState() => _RoyalAnimatedFrameState();
}

class _RoyalAnimatedFrameState extends State<RoyalAnimatedFrame>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _shouldAnimate = false;

  @override
  void initState() {
    super.initState();
    _shouldAnimate = widget.frameUrl.toLowerCase().endsWith('.gif');
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    if (_shouldAnimate) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildAvatarLayer() {
    Widget fallback() => Center(
          child: widget.fillChild
              ? ClipOval(child: widget.child)
              : widget.child,
        );

    if (!RoyalFrameWidget.isRasterFrameUrl(widget.frameUrl)) {
      return fallback();
    }

    return FutureBuilder<double?>(
      future: RoyalFrameWidget.holeRatioFor(widget.frameUrl),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return Center(child: widget.child);
        }
        final double? ratio = snap.data;
        if (ratio == null) return fallback();
        final double d = math.min(widget.size * ratio * 1.08, widget.size * 0.98);
        return SizedBox(
          width: d,
          height: d,
          child: ClipOval(
            child: FittedBox(fit: BoxFit.cover, child: widget.child),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 1. الصورة تُقاس على الفتحة الشفافة داخل الإطار (نفس ترتيب RoyalFrameWidget)
          _buildAvatarLayer(),

          // 2. طبقة التوهج الملكي (نستخدم IgnorePointer لكي لا تمنع النقر)
          if (_shouldAnimate)
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return Container(
                    width: widget.size * 0.9,
                    height: widget.size * 0.9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.2 +
                              (0.1 *
                                  math.sin(_controller.value * 2 * math.pi))),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

          // 3. الإطار في المقدمة ليبقى ظاهراً على حافة الصورة.
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                double scale = 1.0;
                if (_shouldAnimate) {
                  scale =
                      1.0 + (0.03 * math.sin(_controller.value * 2 * math.pi));
                }

                return Transform.scale(
                  scale: scale,
                  child: SmartNetworkImage(
                    widget.frameUrl,
                    width: widget.size,
                    height: widget.size,
                    fit: BoxFit.contain,
                    errorBuilder: (c, e, s) => const SizedBox(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
