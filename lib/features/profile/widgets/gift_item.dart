import 'package:flutter/material.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class GiftItem extends StatefulWidget {
  final int index;
  final IconData? icon;
  final String? imageUrl; // إضافة رابط الصورة
  final Color color;
  final String name;
  final int count;
  final VoidCallback? onTap;

  const GiftItem({
    super.key,
    required this.index,
    this.icon,
    this.imageUrl,
    required this.color,
    required this.name,
    this.count = 1,
    this.onTap,
  });

  @override
  State<GiftItem> createState() => _GiftItemState();
}

class _GiftItemState extends State<GiftItem> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.9).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: LayoutBuilder(builder: (context, constraints) {
          // حجم ديناميكي: لا يتجاوز عرض الخلية في الشبكة
          final size = constraints.maxWidth < 75
              ? constraints.maxWidth
              : 75.0;
          return Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: size,
              width: size,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white,
                    widget.color.withValues(alpha: 0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: widget.color.withValues(alpha: 0.1), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty)
                    SmartNetworkImage(
                      widget.imageUrl!,
                      width: size * 0.55,
                      height: size * 0.55,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Icon(widget.icon ?? Icons.card_giftcard, color: widget.color, size: size * 0.5),
                    )
                  else
                    Icon(widget.icon ?? Icons.card_giftcard, color: widget.color, size: size * 0.5),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: size,
                    child: Text(
                      widget.index < 0 ? "" : widget.name,
                      style: TextStyle(
                        fontSize: 8,
                        color: widget.color.withValues(alpha: 0.8),
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.count > 1)
              Positioned(
                top: -5,
                right: -5,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amber,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 4)
                    ],
                  ),
                  child: Text(
                    'x${widget.count}',
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
          );
        }),
      ),
    );
  }
}
