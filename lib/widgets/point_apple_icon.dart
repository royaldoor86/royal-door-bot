import 'package:flutter/material.dart';

class PointAppleIcon extends StatefulWidget {
  final double size;
  final bool animate;

  const PointAppleIcon({
    super.key,
    this.size = 24,
    this.animate = true,
  });

  @override
  State<PointAppleIcon> createState() => _PointAppleIconState();
}

class _PointAppleIconState extends State<PointAppleIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _rotation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _scale = Tween(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    _rotation = Tween(begin: -0.035, end: 0.035).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apple = Text(
      '\u{1F34E}',
      style: TextStyle(fontSize: widget.size, height: 1),
    );

    if (!widget.animate) return apple;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Transform.rotate(
        angle: _rotation.value,
        child: Transform.scale(scale: _scale.value, child: child),
      ),
      child: apple,
    );
  }
}
