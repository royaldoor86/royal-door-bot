import 'package:flutter/material.dart';
import '../data/royal_voice_catalog.dart';
import 'royal_frame_widget.dart';

/// تحويل اسم أيقونة نصي إلى IconData (للعناصر المخصصة من لوحة التحكم)
IconData iconFromName(String? name) {
  switch (name) {
    case 'diamond': return Icons.diamond;
    case 'bolt': return Icons.bolt;
    case 'favorite': return Icons.favorite;
    case 'shield': return Icons.shield;
    case 'eco': return Icons.eco;
    case 'whatshot': return Icons.whatshot;
    case 'ac_unit': return Icons.ac_unit;
    case 'star': return Icons.star;
    case 'dark_mode': return Icons.dark_mode;
    case 'chair': return Icons.chair;
    case 'auto_awesome': return Icons.auto_awesome;
    case 'workspace_premium': return Icons.workspace_premium;
    case 'military_tech': return Icons.military_tech;
    case 'local_fire_department': return Icons.local_fire_department;
    case 'mic': return Icons.mic;
    case 'nights_stay': return Icons.nights_stay;
    case 'waves': return Icons.waves;
    case 'flutter_dash': return Icons.flutter_dash;
    case 'crown': return Icons.workspace_premium;
    case 'emoji_events': return Icons.emoji_events;
    case 'rocket_launch': return Icons.rocket_launch;
    case 'star_half': return Icons.star_half;
    case 'favorite_border': return Icons.favorite_border;
    case 'nightlight': return Icons.nightlight;
    case 'wb_sunny': return Icons.wb_sunny;
    case 'water_drop': return Icons.water_drop;
    case 'terrain': return Icons.terrain;
    case 'casino': return Icons.casino;
    case 'card_giftcard': return Icons.card_giftcard;
    case 'music_note': return Icons.music_note;
    case 'sports_esports': return Icons.sports_esports;
    case 'emoji_symbols': return Icons.emoji_symbols;
    case 'hexagon': return Icons.hexagon;
    case 'circle': return Icons.circle;
    case 'change_history': return Icons.change_history;
    case 'opacity': return Icons.opacity;
    case 'blur_on': return Icons.blur_on;
    default: return Icons.workspace_premium;
  }
}

Color? colorFromHex(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  var h = hex.replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(v);
}

/// مفتاح الإطار: 'style:<id>' | 'custom:<hexA>,<hexB>,<icon>' | رابط صورة
class VoiceItemKey {
  static String style(String id) => 'style:$id';
  static String custom(Color a, Color b, String iconName) =>
      'custom:${a.toARGB32().toRadixString(16)},${b.toARGB32().toRadixString(16)},$iconName';
  static bool isCustom(String? key) => key != null && key.startsWith('custom:');
  static bool isStyle(String? key) => key != null && key.startsWith('style:');
  static bool isImage(String? key) =>
      key != null &&
      (key.startsWith('http://') || key.startsWith('https://'));

  /// يحلل مفتاحاً مخصصاً إلى MicFrameStyle مؤقت
  static MicFrameStyle? customStyle(String key) {
    if (!isCustom(key)) return null;
    final parts = key.substring(7).split(',');
    if (parts.length < 3) return null;
    final a = colorFromHex(parts[0]);
    final b = colorFromHex(parts[1]);
    if (a == null || b == null) return null;
    return MicFrameStyle(
        id: key,
        name: '',
        price: 0,
        colorA: a,
        colorB: b,
        icon: iconFromName(parts[2]));
  }
}

/// ودجت عرض إطار المايكروفون.
class MicFrameWidget extends StatelessWidget {
  final String? frameKey;
  final Widget child;
  final double size;

  /// لون موحد للغرفة: يعيد تلوين الإطار الإجرائي بلون الشراء
  final Color? accent;

  const MicFrameWidget({
    super.key,
    required this.frameKey,
    required this.child,
    this.size = 66,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    if (frameKey == null || frameKey!.isEmpty) return child;

    if (VoiceItemKey.isStyle(frameKey)) {
      final style = RoyalVoiceCatalog.micFrameById(frameKey!.substring(6));
      if (style != null) return _buildProcedural(_withAccent(style));
      return child;
    }

    if (VoiceItemKey.isCustom(frameKey)) {
      final style = VoiceItemKey.customStyle(frameKey!);
      if (style != null) return _buildProcedural(_withAccent(style));
      return child;
    }

    if (VoiceItemKey.isImage(frameKey)) {
      return RoyalFrameWidget(frameUrl: frameKey, size: size, child: child);
    }

    return child;
  }

  MicFrameStyle _withAccent(MicFrameStyle s) {
    final a = accent;
    if (a == null) return s;
    return MicFrameStyle(
      id: s.id,
      name: s.name,
      price: s.price,
      colorA: a,
      colorB: Color.lerp(a, Colors.black, 0.45) ?? a,
      icon: s.icon,
      crowned: s.crowned,
    );
  }

  Widget _buildProcedural(MicFrameStyle style) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: style.colorA.withValues(alpha: 0.45),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [
                  style.colorA,
                  style.colorB,
                  style.colorA.withValues(alpha: 0.6),
                  style.colorB,
                  style.colorA,
                ],
              ),
            ),
            padding: const EdgeInsets.all(3),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0B0B12),
              ),
              padding: const EdgeInsets.all(2),
              child: ClipOval(child: child),
            ),
          ),
          Positioned(
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0B0B12),
                border: Border.all(color: style.colorA, width: 1),
              ),
              child: Icon(style.icon, size: 10, color: style.colorA),
            ),
          ),
          if (style.crowned)
            Positioned(
              top: -4,
              child: Icon(Icons.workspace_premium,
                  size: 16, color: style.colorA),
            ),
        ],
      ),
    );
  }
}

/// يستخرج لون الإطار الأساسي من مفتاح عنصر صوتي
/// (style:/custom:) — يُستخدم كلون هالة المقعد في الغرف
Color? micFrameAccentFor(String? key) {
  if (key == null || key.isEmpty) return null;
  if (VoiceItemKey.isStyle(key)) {
    return RoyalVoiceCatalog.micFrameById(key.substring(6))?.colorA ??
        RoyalVoiceCatalog.royalSeatById(key.substring(6))?.colorA;
  }
  if (VoiceItemKey.isCustom(key)) {
    return VoiceItemKey.customStyle(key)?.colorA;
  }
  if (VoiceItemKey.isImage(key)) {
    return const Color(0xFFFFD700); // الإطارات المصورة: ذهبي ملكي افتراضي
  }
  return null;
}

/// يحوّل مفتاح المقعد الملكي إلى لوني الإطار والهالة
class RoyalSeatTheme {
  final Color ring;
  final Color glow;
  final bool premium;

  const RoyalSeatTheme({
    required this.ring,
    required this.glow,
    this.premium = false,
  });
}

RoyalSeatTheme? royalSeatThemeFor(String? seatKey) {
  if (seatKey == null || seatKey.isEmpty) return null;
  if (VoiceItemKey.isStyle(seatKey)) {
    final style = RoyalVoiceCatalog.royalSeatById(seatKey.substring(6));
    if (style == null) return null;
    return RoyalSeatTheme(
        ring: style.colorA, glow: style.colorA, premium: true);
  }
  if (VoiceItemKey.isCustom(seatKey)) {
    final style = VoiceItemKey.customStyle(seatKey);
    if (style == null) return null;
    return RoyalSeatTheme(ring: style.colorA, glow: style.colorA, premium: true);
  }
  if (VoiceItemKey.isImage(seatKey)) {
    // مقاعد الصور/GIF: هالة ذهبية ملكية فاخرة
    return const RoyalSeatTheme(
        ring: Color(0xFFFFD700), glow: Color(0xFFFFD700), premium: true);
  }
  return null;
}

/// يعيد رابط صورة المقعد الملكي (يدعم صور GIF) إن كان المفتاح رابطاً
String? royalSeatImageFor(String? seatKey) {
  if (seatKey != null && VoiceItemKey.isImage(seatKey)) return seatKey;
  return null;
}
