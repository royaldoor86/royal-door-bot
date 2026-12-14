import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'royal_privilege_service.dart';
import 'presence_service.dart';

class VIPPrivilegeService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const _rankOrder = {
    'bronze': 1,
    'silver': 2,
    'gold': 3,
    'platinum': 4,
    'diamond': 5,
    'Royal Door': 6,
    'الفيروز': 1,
    'الزمرد': 2,
    'اللؤلؤ': 3,
    'الياقوت': 4,
  };

  static Future<Map<String, dynamic>?> _activeVip(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (!doc.exists) return null;
    final data = doc.data()!;
    final vipStatus = data['vip_status'] is Map
      ? Map<String, dynamic>.from(data['vip_status'] as Map)
      : const <String, dynamic>{};
    final expiry = data['vipExpiryDate'] ?? vipStatus['expiresAt'];
    final expiryDate = expiry is Timestamp ? expiry.toDate() : null;
    final rank = data['vipRank']?.toString() ?? vipStatus['level']?.toString();
    if (rank == null || expiryDate == null || !expiryDate.isAfter(DateTime.now())) {
      return null;
    }
    return {...data, 'vipRank': rank, 'vipExpiryDate': expiryDate};
  }

  static bool _hasRank(Map<String, dynamic> data, String requiredRank) {
    final actual = _rankOrder[data['vipRank']?.toString()] ?? 0;
    return actual >= (_rankOrder[requiredRank] ?? 99);
  }

  /// تأثير الدخول → امتياز entry_effect
  static Future<bool> hasRoyalEntryEffect(String userId) async {
    if (await _hasVipPrivilege(userId, 'entry_effect')) return true;
    try {
      final data = await _activeVip(userId);
      return data != null && _hasRank(data, 'platinum');
    } catch (e) {
      return false;
    }
  }

  static Future<bool> toggleVIPIncognito(String userId) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return false;

      final data = await _activeVip(userId);
      if (data == null || !_hasRank(data, 'silver')) return false;
      final currentStatus = data['vipIncognito'] ?? false;
      final newStatus = !currentStatus;

      await _db.collection('users').doc(userId).update({
        'vipIncognito': newStatus,
      });

      // تفعيل التخفي فوراً في نظام التواجد (يخفي من قوائم المتصلين)
      await PresenceService().setIncognito(newStatus);

      return newStatus;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> activateVIPVerification(String userId) async {
    try {
      final data = await _activeVip(userId);
      if (data == null || !_hasRank(data, 'bronze')) return false;
      await _db.collection('users').doc(userId).update({
        'vipVerification': true,
        'vipVerificationAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      return false;
    }
  }

  /// فحص امتياز royal مرتبط بعضوية VIP (يقرأ privilegeSettings الممنوحة عند الشراء)
  static Future<bool> _hasVipPrivilege(String userId, String id) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return false;
      final data = doc.data()!;
      final lvl = (data['userLevel'] ?? data['level'] ?? 1) is num
          ? ((data['userLevel'] ?? data['level']) as num).toInt()
          : 1;
      return RoyalPrivilegeService.hasPrivilege(
        userLevel: lvl,
        privilegeSettings:
            Map<String, dynamic>.from(data['privilegeSettings'] as Map? ?? {}),
        privileges: data['privileges'] as List? ?? const [],
        id: id,
      );
    } catch (_) {
      return false;
    }
  }

  /// هل لديه إطار متحرك؟ → امتياز elite_frame (إطار GIF النخبة)
  static Future<bool> hasAnimatedFrame(String userId) async {
    if (await _hasVipPrivilege(userId, 'elite_frame')) return true;
    try {
      final data = await _activeVip(userId);
      return data != null && _hasRank(data, 'silver');
    } catch (e) {
      return false;
    }
  }

  /// حماية الطرد → امتياز anti_kick
  static Future<bool> hasVIPKickProtection(String userId) async {
    if (await _hasVipPrivilege(userId, 'anti_kick')) return true;
    try {
      final data = await _activeVip(userId);
      return data != null && _hasRank(data, 'bronze');
    } catch (e) {
      return false;
    }
  }

  static Future<double> getXPMultiplier(String userId) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return 1.0;

      final data = await _activeVip(userId);
      if (data == null) return 1.0;
      return (data['harvestBoost'] ?? data['vipXPMultiplier'] ?? 1.0).toDouble();
    } catch (e) {
      return 1.0;
    }
  }

  static Future<bool> hasPrioritySupport(String userId) async {
    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return false;

      final data = await _activeVip(userId);
      return data != null && _hasRank(data, 'platinum');
    } catch (e) {
      return false;
    }
  }

  /// خصم المتجر → امتياز store_coupons (يُطبَّق فعلياً في المتجر)
  static Future<double> getStoreDiscount(String userId) async {
    try {
      if (await _hasVipPrivilege(userId, 'store_coupons')) return 0.20;
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return 0.0;
      final data = doc.data()!;
      if (data['vipExpiryDate'] is Timestamp &&
          (data['vipExpiryDate'] as Timestamp).toDate().isAfter(DateTime.now())) {
        return (data['vipStoreDiscount'] ?? 0.0).toDouble();
      }
      return 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  /// هدية VIP اليومية الحقيقية: مرة واحدة يومياً — نقاط + نجوم
  static const int _dailyGiftPoints = 100; // للعرض فقط — القيمة الفعلية في السيرفر
  static const int _dailyGiftStars = 100;

  static Future<bool> sendVIPDailyGifts(String userId) async {
    try {
      final data = await _activeVip(userId);
      if (data == null || !_hasRank(data, 'gold')) return false;

      // فحص الاستحقاق: مرة واحدة لكل يوم تقويمي
      final lastClaim = data['vipLastGiftClaim'];
      final lastDate = lastClaim is Timestamp ? lastClaim.toDate() : null;
      final now = DateTime.now();
      if (lastDate != null &&
          lastDate.year == now.year &&
          lastDate.month == now.month &&
          lastDate.day == now.day) {
        return false; // تم الاستلام اليوم بالفعل
      }

      // الاستحقاق والهدايا يتمان في السيرفر — لا يمكن للتلاعب تكرارها
      await FirebaseFunctions.instance
          .httpsCallable('claimVipDailyGift')
          .call();
      return true;
    } catch (e) {
      return false;
    }
  }

  static Future<void> applyVIPPrivileges(String userId) async {
    try {
      final data = await _activeVip(userId);
      if (data == null) return;
      final rank = _rankOrder[data['vipRank']?.toString()] ?? 0;
      await _db.collection('users').doc(userId).update({
        'isVIP': true,
        'isVerified': rank >= 1,
        'hasAntiKick': rank >= 2,
        'canSeeInvisible': rank >= 2,
        'hasGlowingName': rank >= 2,
        'hasGlobalArrival': rank >= 1,
        'canBypassLocks': rank >= 4,
        'vipStoreDiscount': rank >= 2 ? 0.20 : 0.0,
        'vipActivatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      rethrow;
    }
  }

  static Future<void> removeVIPPrivileges(String userId) async {
    try {
      await _db.collection('users').doc(userId).update({
        'isVIP': false,
      });
    } catch (e) {
      rethrow;
    }
  }
}
