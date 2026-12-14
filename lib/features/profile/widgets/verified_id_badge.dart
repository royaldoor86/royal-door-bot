import 'package:flutter/material.dart';

class VerifiedIdBadge extends StatelessWidget {
  final bool isVerified;
  final String? verificationColor;
  final double size;

  const VerifiedIdBadge({
    super.key,
    required this.isVerified,
    required this.verificationColor,
    this.size = 20,
  });

  Color get _color {
    final value = verificationColor?.replaceAll('#', '');
    if (value == null || value.isEmpty) return Colors.blue;

    try {
      final normalized = value.length == 6 ? 'FF$value' : value;
      return Color(int.parse('0x$normalized'));
    } catch (_) {
      return Colors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isVerified && (verificationColor == null || verificationColor!.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Icon(Icons.verified, color: _color, size: size);
  }
}
