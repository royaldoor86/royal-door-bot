import 'package:flutter/material.dart';

/// نمط إطار مايكروفون إجرائي (بدون صور — يُرسم بالكود)
class MicFrameStyle {
  final String id;
  final String name;
  final int price;
  final Color colorA;
  final Color colorB;
  final IconData icon;
  final bool crowned; // إطار بتاج ملكي

  const MicFrameStyle({
    required this.id,
    required this.name,
    required this.price,
    required this.colorA,
    required this.colorB,
    required this.icon,
    this.crowned = false,
  });
}

/// نمط مقعد رويال إجرائي
class RoyalSeatStyle {
  final String id;
  final String name;
  final int price;
  final Color colorA;
  final Color colorB;
  final IconData icon;

  const RoyalSeatStyle({
    required this.id,
    required this.name,
    required this.price,
    required this.colorA,
    required this.colorB,
    required this.icon,
  });
}

/// كتالوج عناصر الصوت الملكية — الألوان فخمة وملكية
class RoyalVoiceCatalog {
  RoyalVoiceCatalog._();

  /// سعر إطار المايك الموحد
  static const int micFramePrice = 5000;

  /// سعر الفقاعة الموحد
  static const int bubblePrice = 10000;

  /// سعر مقعد رويال الموحد
  static const int royalSeatPrice = 15000;

  static const List<MicFrameStyle> micFrames = [
    MicFrameStyle(id: 'mf_gold_royal', name: 'التاج الذهبي', price: 5000, colorA: Color(0xFFFFD700), colorB: Color(0xFFB8860B), icon: Icons.workspace_premium, crowned: true),
    MicFrameStyle(id: 'mf_royal_purple', name: 'البنفسج الملكي', price: 5000, colorA: Color(0xFF9B59B6), colorB: Color(0xFF4A235A), icon: Icons.military_tech, crowned: true),
    MicFrameStyle(id: 'mf_imperial_red', name: 'القرمزي الإمبراطوري', price: 5000, colorA: Color(0xFFE74C3C), colorB: Color(0xFF78281F), icon: Icons.local_fire_department, crowned: true),
    MicFrameStyle(id: 'mf_sapphire', name: 'الياقوت الأزرق', price: 5000, colorA: Color(0xFF3498DB), colorB: Color(0xFF1B4F72), icon: Icons.diamond),
    MicFrameStyle(id: 'mf_emerald', name: 'الزمرد الأخضر', price: 5000, colorA: Color(0xFF2ECC71), colorB: Color(0xFF145A32), icon: Icons.eco),
    MicFrameStyle(id: 'mf_ruby', name: 'الياقوت الأحمر', price: 5000, colorA: Color(0xFFFF2E63), colorB: Color(0xFF990033), icon: Icons.favorite),
    MicFrameStyle(id: 'mf_obsidian', name: 'الأوبسيديان الأسود', price: 5000, colorA: Color(0xFF636E72), colorB: Color(0xFF2D3436), icon: Icons.nights_stay),
    MicFrameStyle(id: 'mf_silver', name: 'الفضي الإمبراطوري', price: 5000, colorA: Color(0xFFE8E8E8), colorB: Color(0xFF7F8C8D), icon: Icons.shield),
    MicFrameStyle(id: 'mf_cyan_glow', name: 'التوهج السماوي', price: 5000, colorA: Color(0xFF00E5FF), colorB: Color(0xFF006064), icon: Icons.bolt),
    MicFrameStyle(id: 'mf_magenta', name: 'الماجنتا الملكي', price: 5000, colorA: Color(0xFFE91E63), colorB: Color(0xFF880E4F), icon: Icons.auto_awesome),
    MicFrameStyle(id: 'mf_orange_fire', name: 'لهب البركان', price: 5000, colorA: Color(0xFFFF9800), colorB: Color(0xFFBF360C), icon: Icons.whatshot),
    MicFrameStyle(id: 'mf_ice_blue', name: 'جليد القطب', price: 5000, colorA: Color(0xFF81D4FA), colorB: Color(0xFF0277BD), icon: Icons.ac_unit),
    MicFrameStyle(id: 'mf_neon_green', name: 'نيون matrix', price: 5000, colorA: Color(0xFF00FF88), colorB: Color(0xFF004422), icon: Icons.terminal),
    MicFrameStyle(id: 'mf_copper', name: 'النحاس الملكي', price: 5000, colorA: Color(0xFFCD7F32), colorB: Color(0xFF6E3B0E), icon: Icons.hardware),
    MicFrameStyle(id: 'mf_pearl', name: 'اللؤلؤ الأبيض', price: 5000, colorA: Color(0xFFF5F5F5), colorB: Color(0xFFB0BEC5), icon: Icons.circle),
    MicFrameStyle(id: 'mf_midnight', name: 'منتصف الليل', price: 5000, colorA: Color(0xFF5C6BC0), colorB: Color(0xFF1A237E), icon: Icons.nightlight),
    MicFrameStyle(id: 'mf_sunset', name: 'غروب الشمس', price: 5000, colorA: Color(0xFFFF7043), colorB: Color(0xFF4E130A), icon: Icons.wb_twilight),
    MicFrameStyle(id: 'mf_forest', name: 'الغابة البدائية', price: 5000, colorA: Color(0xFF66BB6A), colorB: Color(0xFF1B3A1B), icon: Icons.forest),
    MicFrameStyle(id: 'mf_ocean', name: 'عمق المحيط', price: 5000, colorA: Color(0xFF26C6DA), colorB: Color(0xFF004D40), icon: Icons.waves),
    MicFrameStyle(id: 'mf_throne', name: 'عرش الملك', price: 5000, colorA: Color(0xFFFFD700), colorB: Color(0xFF8B0000), icon: Icons.chair, crowned: true),
    MicFrameStyle(id: 'mf_crown_fire', name: 'تاج اللهب', price: 5000, colorA: Color(0xFFFF6D00), colorB: Color(0xFFB71C1C), icon: Icons.local_fire_department, crowned: true),
    MicFrameStyle(id: 'mf_diamond_royal', name: 'ماسة الملك', price: 5000, colorA: Color(0xFF00E5FF), colorB: Color(0xFF311B92), icon: Icons.diamond, crowned: true),
    MicFrameStyle(id: 'mf_shadow', name: 'ظل الإمبراطور', price: 5000, colorA: Color(0xFF455A64), colorB: Color(0xFF101418), icon: Icons.visibility_off, crowned: true),
    MicFrameStyle(id: 'mf_blood_royal', name: 'دماء التاج', price: 5000, colorA: Color(0xFFD50000), colorB: Color(0xFF3E0000), icon: Icons.bloodtype, crowned: true),
    MicFrameStyle(id: 'mf_arctic', name: 'قطب ثلجي', price: 5000, colorA: Color(0xFFB3E5FC), colorB: Color(0xFF01579B), icon: Icons.severe_cold),
    MicFrameStyle(id: 'mf_sakura', name: 'زهرة الكرز', price: 5000, colorA: Color(0xFFF8BBD0), colorB: Color(0xFFAD1457), icon: Icons.local_florist),
    MicFrameStyle(id: 'mf_electric', name: 'كهربائي', price: 5000, colorA: Color(0xFFFFEA00), colorB: Color(0xFF1A1A00), icon: Icons.battery_charging_full),
    MicFrameStyle(id: 'mf_cosmic', name: 'كوزميك الفضاء', price: 5000, colorA: Color(0xFF7C4DFF), colorB: Color(0xFF0D0221), icon: Icons.dark_mode),
    MicFrameStyle(id: 'mf_golden_age', name: 'العصر الذهبي', price: 5000, colorA: Color(0xFFFFF176), colorB: Color(0xFF795548), icon: Icons.star, crowned: true),
    MicFrameStyle(id: 'mf_phoenix', name: 'العنقاء', price: 5000, colorA: Color(0xFFFFAB40), colorB: Color(0xFF4E342E), icon: Icons.flutter_dash, crowned: true),
  ];

  static MicFrameStyle? micFrameById(String id) {
    for (final f in micFrames) {
      if (f.id == id) return f;
    }
    return null;
  }

  static const List<RoyalSeatStyle> royalSeats = [
    RoyalSeatStyle(id: 'rs_throne_gold', name: 'عرش الذهب', price: 15000, colorA: Color(0xFFFFD700), colorB: Color(0xFFB8860B), icon: Icons.chair),
    RoyalSeatStyle(id: 'rs_imperial_purple', name: 'عرش الإمبراطورية', price: 15000, colorA: Color(0xFF9B59B6), colorB: Color(0xFF3D1C4E), icon: Icons.chair_alt),
    RoyalSeatStyle(id: 'rs_crimson', name: 'العرش القرمزي', price: 15000, colorA: Color(0xFFE74C3C), colorB: Color(0xFF641E16), icon: Icons.weekend),
    RoyalSeatStyle(id: 'rs_sapphire', name: 'عرش الياقوت', price: 15000, colorA: Color(0xFF3498DB), colorB: Color(0xFF154360), icon: Icons.airline_seat_recline_normal),
    RoyalSeatStyle(id: 'rs_emerald', name: 'عرش الزمرد', price: 15000, colorA: Color(0xFF2ECC71), colorB: Color(0xFF1E8449), icon: Icons.chair),
    RoyalSeatStyle(id: 'rs_obsidian', name: 'عرش الأوبسيديان', price: 15000, colorA: Color(0xFF78909C), colorB: Color(0xFF102027), icon: Icons.chair),
    RoyalSeatStyle(id: 'rs_celestial', name: 'العرش السماوي', price: 15000, colorA: Color(0xFF00E5FF), colorB: Color(0xFF006064), icon: Icons.auto_awesome),
    RoyalSeatStyle(id: 'rs_solar', name: 'عرش الشمس', price: 15000, colorA: Color(0xFFFFB300), colorB: Color(0xFFBF360C), icon: Icons.wb_sunny),
    RoyalSeatStyle(id: 'rs_lunar', name: 'عرش القمر', price: 15000, colorA: Color(0xFFB388FF), colorB: Color(0xFF311B92), icon: Icons.nightlight),
    RoyalSeatStyle(id: 'rs_diamond', name: 'عرش الماسة', price: 15000, colorA: Color(0xFF80DEEA), colorB: Color(0xFF004D40), icon: Icons.diamond),
  ];

  static RoyalSeatStyle? royalSeatById(String id) {
    for (final s in royalSeats) {
      if (s.id == id) return s;
    }
    return null;
  }
}
