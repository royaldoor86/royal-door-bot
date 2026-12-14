import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class BadgeService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  /// تفعيل شارة للمستخدم وإضافتها لمقتنياته بشكل حقيقي
  static Future<void> equipBadge({
    required String badgeName,
    required String badgeIcon,
    required String category,
    required bool isImage,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw 'يجب تسجيل الدخول أولاً';

    final userRef = _db.collection('users').doc(user.uid);
    final inventoryRef = userRef.collection('inventory');

    final invQuery = await inventoryRef
        .where('icon', isEqualTo: badgeIcon)
        .limit(1)
        .get();
    final batch = _db.batch();
    batch.update(userRef, {'activeBadge': badgeIcon});

    if (invQuery.docs.isEmpty) {
      final newBadgeDoc = inventoryRef.doc();
      batch.set(newBadgeDoc, {
        'type': 'badge',
        'name': badgeName,
        'icon': badgeIcon,
        'category': category,
        'isImage': isImage,
        'acquiredAt': FieldValue.serverTimestamp(),
        'isPermanent': true,
      });
    }
    await batch.commit();
  }

  /// التحقق من استحقاق شارات الإنجاز التلقائية (مثل ليفل معين أو عدد هدايا)
  static Future<void> checkAndGrantAchievementBadges(
      Map<String, dynamic> userData) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    final int userLevel = (userData['userLevel'] ?? 1).toInt();
    final String vipRank = userData['vipRank'] ?? '';

    // مثال: شارة "الملك الذهبي" لمن يصل لليفل 20 أو لديه اشتراك رويال
    if (userLevel >= 20 || vipRank == 'Royal Door') {
      await _grantBadgeIfMissing(uid, 'الملك الذهبي', '👑', 'badge');
    }

    // مثال: شارة "درع رويال" للمشتركين في VIP
    if (vipRank.isNotEmpty) {
      await _grantBadgeIfMissing(uid, 'درع رويال', '🛡️', 'badge');
    }
  }

  static Future<void> _grantBadgeIfMissing(
      String uid, String name, String icon, String category) async {
    final invRef = _db.collection('users').doc(uid).collection('inventory');
    final query = await invRef.where('icon', isEqualTo: icon).get();

    if (query.docs.isEmpty) {
      await invRef.add({
        'type': 'badge',
        'name': name,
        'icon': icon,
        'category': category,
        'isImage': false,
        'acquiredAt': FieldValue.serverTimestamp(),
        'isPermanent': true,
      });
    }
  }
}
