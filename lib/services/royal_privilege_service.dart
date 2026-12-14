import 'package:flutter/material.dart';

/// تعريف امتياز ملكي واحد
class RoyalPrivilegeItem {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final int unlockLevel;
  final Color color;

  const RoyalPrivilegeItem({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.unlockLevel,
    required this.color,
  });
}

/// المحرك المركزي للامتيازات الملكية.
///
/// القاعدة:
/// - كل امتياز له مستوى فتح (unlockLevel).
/// - `privilegeSettings[id]` في وثيقة المستخدم يعمل كتحكم يدوي:
///   - `true`  => ممنوح يدوياً حتى لو المستوى غير كافٍ
///   - `false` => ملغى يدوياً حتى لو المستوى كافٍ
///   - غائب    => يتبع مستوى المستخدم
/// - قائمة `privileges[]` في الوثيقة تمنح الامتياز مباشرة (نظام قديم).
class RoyalPrivilegeService {
  RoyalPrivilegeService._();

  /// كتالوج الامتيازات الملكية الـ30 (نفس المعرفات المستخدمة في royal_level_page)
  static const List<RoyalPrivilegeItem> catalog = [
    RoyalPrivilegeItem(
        id: 'mic_frame',
        title: 'إطار ميكروفون حصري',
        description: 'إطار مخصص حول صورة المايك في الغرف الصوتية',
        icon: Icons.mic_external_on,
        unlockLevel: 1,
        color: Colors.greenAccent),
    RoyalPrivilegeItem(
        id: 'exclusive_badge',
        title: 'شارة حصرية',
        description: 'شارة عضوية حصرية بجانب الاسم',
        icon: Icons.stars,
        unlockLevel: 1,
        color: Colors.amberAccent),
    RoyalPrivilegeItem(
        id: 'status_badge',
        title: 'شارة الحالة',
        description: 'شارة حالة مميزة في الملف الشخصي',
        icon: Icons.workspace_premium,
        unlockLevel: 1,
        color: Colors.blueAccent),
    RoyalPrivilegeItem(
        id: 'chat_bubble',
        title: 'فقاعة حصرية',
        description: 'فقاعة شات حصرية لرسائلك',
        icon: Icons.chat_bubble,
        unlockLevel: 2,
        color: Colors.pinkAccent),
    RoyalPrivilegeItem(
        id: 'follow_limit',
        title: 'زيادة حد المتابعة',
        description: 'حد أعلى لعدد المتابِعين',
        icon: Icons.person_add,
        unlockLevel: 1,
        color: Colors.tealAccent),
    RoyalPrivilegeItem(
        id: 'friends_limit',
        title: 'زيادة حد الأصدقاء',
        description: 'حد أعلى لعدد الأصدقاء',
        icon: Icons.people,
        unlockLevel: 1,
        color: Colors.orangeAccent),
    RoyalPrivilegeItem(
        id: 'entry_statement',
        title: 'بيان الدخول',
        description: 'رسالة دخول مميزة عند دخول الغرف',
        icon: Icons.login,
        unlockLevel: 3,
        color: Colors.lightBlueAccent),
    RoyalPrivilegeItem(
        id: 'hide_country',
        title: 'إخفاء الدولة',
        description: 'عدم إظهار علم الدولة في البروفايل',
        icon: Icons.public_off,
        unlockLevel: 4,
        color: Colors.grey),
    RoyalPrivilegeItem(
        id: 'hide_last_seen',
        title: 'إخفاء آخر ظهور',
        description: 'إخفاء وقت آخر ظهور عن الآخرين',
        icon: Icons.timer_off,
        unlockLevel: 5,
        color: Colors.redAccent),
    RoyalPrivilegeItem(
        id: 'game_exp',
        title: 'خبرة الألعاب x2',
        description: 'مضاعفة خبرة الألعاب والبطولات',
        icon: Icons.sports_esports,
        unlockLevel: 6,
        color: Colors.indigoAccent),
    RoyalPrivilegeItem(
        id: 'exclusive_car',
        title: 'مركبة حصرية',
        description: 'الوصول لمركبات حصرية في المتجر',
        icon: Icons.directions_car,
        unlockLevel: 7,
        color: Colors.amber),
    RoyalPrivilegeItem(
        id: 'stream_banner',
        title: 'بانر البث المباشر',
        description: 'بانر مخصص أثناء البث المباشر',
        icon: Icons.live_tv,
        unlockLevel: 7,
        color: Colors.red),
    RoyalPrivilegeItem(
        id: 'anti_mute',
        title: 'منع حظر الكتابة',
        description: 'لا يمكن كتمك إدارياً في الغرف',
        icon: Icons.speaker_notes_off,
        unlockLevel: 8,
        color: Colors.deepPurpleAccent),
    RoyalPrivilegeItem(
        id: 'extra_exp',
        title: 'مكافأة EXP إضافية',
        description: 'خبرة مضاعفة من الأنشطة العامة',
        icon: Icons.card_giftcard,
        unlockLevel: 9,
        color: Colors.lightGreenAccent),
    RoyalPrivilegeItem(
        id: 'mystery_man',
        title: 'الرجل الغامض',
        description: 'الدخول للغرف بشكل متخفي دون إظهار هويتك',
        icon: Icons.masks,
        unlockLevel: 9,
        color: Colors.white),
    RoyalPrivilegeItem(
        id: 'exclusive_seat',
        title: 'مقعد رويال حصري',
        description: 'مقاعد مميزة في الغرف الصوتية',
        icon: Icons.chair,
        unlockLevel: 10,
        color: Colors.brown),
    RoyalPrivilegeItem(
        id: 'entry_effect',
        title: 'تأثير دخول ملكي',
        description: 'تأثير دخول فاخر عند دخول الغرف',
        icon: Icons.auto_awesome,
        unlockLevel: 10,
        color: Colors.yellowAccent),
    RoyalPrivilegeItem(
        id: 'monthly_gift',
        title: 'هدية حصرية شهرياً',
        description: 'هدية مجانية كل شهر لل members',
        icon: Icons.card_membership,
        unlockLevel: 10,
        color: Colors.deepOrangeAccent),
    RoyalPrivilegeItem(
        id: 'glowing_name',
        title: 'اسم ملون متوهج',
        description: 'اسمك يظهر بتوهج ملكي مميز',
        icon: Icons.color_lens,
        unlockLevel: 11,
        color: Colors.cyan),
    RoyalPrivilegeItem(
        id: 'store_coupons',
        title: 'قسائم متجر مجانية',
        description: 'قسائم خصم دورية في المتجر',
        icon: Icons.confirmation_number,
        unlockLevel: 11,
        color: Colors.purple),
    RoyalPrivilegeItem(
        id: 'freeze_charm',
        title: 'تجميد الجاذبية',
        description: 'تجميد مستوى الجاذبية من الانخفاض',
        icon: Icons.ac_unit,
        unlockLevel: 12,
        color: Colors.blue),
    RoyalPrivilegeItem(
        id: 'animated_profile',
        title: 'بروفايل متحرك',
        description: 'عناصر متحركة في ملفك الشخصي',
        icon: Icons.animation,
        unlockLevel: 13,
        color: Colors.pink),
    RoyalPrivilegeItem(
        id: 'anti_remove',
        title: 'مضاد للإزالة',
        description: 'حماية من الإزالة من العائلات والمجموعات',
        icon: Icons.security,
        unlockLevel: 14,
        color: Colors.green),
    RoyalPrivilegeItem(
        id: 'hide_rank',
        title: 'إخفاء الترتيب',
        description: 'عدم ظهور اسمك في قوائم الترتيب',
        icon: Icons.list_alt,
        unlockLevel: 15,
        color: Colors.white54),
    RoyalPrivilegeItem(
        id: 'elite_frame',
        title: 'إطار بروفايل فاخر',
        description: 'إطار بروفايل فاخر حصري',
        icon: Icons.crop_free,
        unlockLevel: 16,
        color: Colors.amberAccent),
    RoyalPrivilegeItem(
        id: 'profile_deco',
        title: 'تزيين البروفايل',
        description: 'عناصر تزيينية إضافية في البروفايل',
        icon: Icons.style,
        unlockLevel: 16,
        color: Colors.deepPurple),
    RoyalPrivilegeItem(
        id: 'global_promo_notif',
        title: 'إشعار ترقية عالمي',
        description: 'إشعار عام عند ترقية مستواك',
        icon: Icons.trending_up,
        unlockLevel: 17,
        color: Colors.orange),
    RoyalPrivilegeItem(
        id: 'special_id',
        title: 'رقم تعريفي مميز',
        description: 'Royal ID مخصص من اختيارك',
        icon: Icons.badge,
        unlockLevel: 17,
        color: Colors.teal),
    RoyalPrivilegeItem(
        id: 'anti_kick',
        title: 'مضاد للطرد',
        description: 'لا يمكن طردك من الغرف الصوتية',
        icon: Icons.admin_panel_settings,
        unlockLevel: 18,
        color: Colors.redAccent),
    RoyalPrivilegeItem(
        id: 'military_frame',
        title: 'إطار عسكري ملكي',
        description: 'إطار عسكري فاخر لملفك',
        icon: Icons.military_tech,
        unlockLevel: 18,
        color: Colors.yellow),
    RoyalPrivilegeItem(
        id: 'vip_welcome',
        title: 'شاشة ترحيب VIP',
        description: 'شاشة ترحيب خاصة عند دخولك',
        icon: Icons.celebration,
        unlockLevel: 19,
        color: Colors.pinkAccent),
    RoyalPrivilegeItem(
        id: 'custom_car',
        title: 'مركبة مخصصة',
        description: 'مركبة مخصصة حسب طلبك',
        icon: Icons.commute,
        unlockLevel: 19,
        color: Colors.lightBlue),
    RoyalPrivilegeItem(
        id: 'crowned_title',
        title: 'لقب ملكي متوج',
        description: 'لقب "الحائز على التاج" في ملفك',
        icon: Icons.star_half,
        unlockLevel: 20,
        color: Colors.amber),
    RoyalPrivilegeItem(
        id: 'admin_gifts',
        title: 'هدايا الإدارة',
        description: 'هدايا حصرية من الإدارة',
        icon: Icons.redeem,
        unlockLevel: 20,
        color: Colors.red),
    RoyalPrivilegeItem(
        id: 'account_verify',
        title: 'توثيق الحساب',
        description: 'علامة توثيق الحساب الرسمية',
        icon: Icons.verified,
        unlockLevel: 20,
        color: Colors.blueAccent),
  ];

  /// عتبات XP لكل مستوى — مطابقة LEVEL_THRESHOLDS في functions/src/levels.ts
  static const List<int> xpThresholds = [
    0, 1000, 3000, 7000, 15000, 40000, 100000, 250000, 500000, 1000000,
    2000000, 4000000, 8000000, 15000000, 30000000, 50000000, 80000000,
    120000000, 200000000, 350000000,
  ];

  /// يحسب المستوى الملكي من إجمالي royalXP (1..20)
  static int levelForXp(int xp) {
    int level = 1;
    for (int i = 0; i < xpThresholds.length; i++) {
      if (xp >= xpThresholds[i]) level = i + 1;
    }
    return level.clamp(1, 20);
  }

  /// الامتيازات المفتوحة تلقائياً حسب مستوى المستخدم
  static Set<String> unlockedByLevel(int userLevel) {
    final level = userLevel.clamp(1, 30).toInt();
    return catalog
        .where((p) => p.unlockLevel <= level)
        .map((p) => p.id)
        .toSet();
  }

  /// هل الامتياز مفعّل فعلياً للمستخدم؟
  ///
  /// [userLevel] مستوى رويال، [privilegeSettings] خريطة الإعدادات اليدوية،
  /// [privileges] قائمة الامتيازات الممنوحة مباشرة من الوثيقة.
  static bool hasPrivilege({
    required int userLevel,
    Map<String, dynamic> privilegeSettings = const {},
    List<dynamic> privileges = const [],
    required String id,
  }) {
    // التحكم اليدوي له الأولوية على مستوى الفتح
    final manual = privilegeSettings[id];
    if (manual is bool) return manual;
    if (unlockedByLevel(userLevel).contains(id)) return true;
    return privileges.contains(id);
  }

  /// كل الامتيازات المفعّلة فعلياً للمستخدم
  static Set<String> effectivePrivilegeIds({
    required int userLevel,
    Map<String, dynamic> privilegeSettings = const {},
    List<dynamic> privileges = const [],
  }) {
    final result = unlockedByLevel(userLevel);
    for (final entry in privilegeSettings.entries) {
      if (entry.value == true) {
        result.add(entry.key.toString());
      } else if (entry.value == false && catalog.any((p) => p.id == entry.key)) {
        result.remove(entry.key.toString());
      }
    }
    for (final p in privileges) {
      result.add(p.toString());
    }
    return result;
  }

  /// مضاعف خبرة الألعاب (امتياز game_exp) — يضاعف XP في المسارات اللعبة
  static int gameXpMultiplier({
    required int userLevel,
    Map<String, dynamic> privilegeSettings = const {},
    List<dynamic> privileges = const [],
  }) {
    return hasPrivilege(
            userLevel: userLevel,
            privilegeSettings: privilegeSettings,
            privileges: privileges,
            id: 'game_exp')
        ? 2
        : 1;
  }

  /// مضاعف الخبرة العامة (امتياز extra_exp)
  static int extraXpMultiplier({
    required int userLevel,
    Map<String, dynamic> privilegeSettings = const {},
    List<dynamic> privileges = const [],
  }) {
    return hasPrivilege(
            userLevel: userLevel,
            privilegeSettings: privilegeSettings,
            privileges: privileges,
            id: 'extra_exp')
        ? 2
        : 1;
  }
}
