import 'package:cloud_firestore/cloud_firestore.dart';
import 'royal_privilege_service.dart';

class PrivilegeService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// يجلب وثيقة المستخدم مرة واحدة ويحسب الامتيازات عبر المحرك المركزي
  /// (مستوى المستخدم + التحكم اليدوي privilegeSettings + قائمة privileges)
  static Future<Map<String, dynamic>?> _fetchUserData(String userId) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return null;
      return doc.data();
    } catch (e) {
      return null;
    }
  }

  static bool _hasPrivilegeInData(
      Map<String, dynamic> data, String privilege) {
    final userLevel = (data['userLevel'] ?? data['level'] ?? 1) is num
        ? ((data['userLevel'] ?? data['level']) as num).toInt()
        : 1;
    return RoyalPrivilegeService.hasPrivilege(
      userLevel: userLevel,
      privilegeSettings:
          Map<String, dynamic>.from(data['privilegeSettings'] as Map? ?? {}),
      privileges: data['privileges'] as List? ?? const [],
      id: privilege,
    );
  }

  static Future<bool> hasPrivilege(String userId, String privilege) async {
    final data = await _fetchUserData(userId);
    if (data == null) return false;
    return _hasPrivilegeInData(data, privilege);
  }

  /// نسخة متزامنة لبيانات وثيقة مستخدم مُجلوبة مسبقاً
  static bool hasPrivilegeInData(Map<String, dynamic> data, String privilege) =>
      _hasPrivilegeInData(data, privilege);

  static Future<List<String>> getActivePrivileges(String userId) async {
    try {
      final data = await _fetchUserData(userId);
      if (data == null) return [];

      final userLevel = (data['userLevel'] ?? data['level'] ?? 1) is num
          ? ((data['userLevel'] ?? data['level']) as num).toInt()
          : 1;
      final effective = RoyalPrivilegeService.effectivePrivilegeIds(
        userLevel: userLevel,
        privilegeSettings:
            Map<String, dynamic>.from(data['privilegeSettings'] as Map? ?? {}),
        privileges: data['privileges'] as List? ?? const [],
      );

      // نرجع معرفات الكتالوج المعروفة + أي معرفات مخصصة إضافية
      final known = RoyalPrivilegeService.catalog.map((p) => p.id).toSet();
      final extras = <String>[];
      final rawPrivileges = data['privileges'] as List? ?? const [];
      for (final p in rawPrivileges) {
        final s = p.toString();
        if (!known.contains(s)) extras.add(s);
      }
      final settings =
          Map<String, dynamic>.from(data['privilegeSettings'] as Map? ?? {});
      for (final key in settings.keys) {
        if (settings[key] == true && !known.contains(key)) {
          extras.add(key);
        }
      }

      return [
        ...RoyalPrivilegeService.catalog
            .where((p) => effective.contains(p.id))
            .map((p) => p.id),
        ...extras,
      ];
    } catch (e) {
      return [];
    }
  }

  static Future<void> grantPrivilege(String userId, String privilege) async {
    try {
      await _db.collection('users').doc(userId).update({
        'privileges': FieldValue.arrayUnion([privilege])
      });
    } catch (e) {
      rethrow;
    }
  }

  static Future<void> revokePrivilege(String userId, String privilege) async {
    try {
      await _db.collection('users').doc(userId).update({
        'privileges': FieldValue.arrayRemove([privilege])
      });
    } catch (e) {
      rethrow;
    }
  }
}
