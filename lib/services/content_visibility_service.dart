import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'firestore_service.dart';

/// يتحكم في رؤية المحتوى الاجتماعي (ريلز / قصص / منشورات) — نظام مغلق:
///
/// - لا يظهر أي محتوى إلا لأشخاص لهم علاقة بصاحب المحتوى:
///   المتابعون (followers) والأصدقاء (friends) — مثل تيك توك/إنستغرام
///   في وضع الحسابات الخاصة، لكن مطبّق على مستوى الشبكة كلها.
/// - صاحب المحتوى يرى كل شيء خاص به.
/// - الغرباء لا يرون أي ريلز/قصة/منشور حتى لو كان الحساب عاماً.
///
/// ملاحظة: هذه فلترة واجهة مستخدم. الإنفاذ الحقيقي للمستندات المفردة
/// يتم في firestore.rules (allow get)، وللإشعارات في Cloud Functions.
class ContentVisibilityService {
  ContentVisibilityService._();
  static final ContentVisibilityService instance = ContentVisibilityService._();

  final FirestoreService _firestore = FirestoreService();

  String? get _myUid => FirebaseAuth.instance.currentUser?.uid;

  /// network = أنا + من أتابعهم + أصدقائي — تُخزَّن مؤقتاً ~20 ثانية
  /// لأن filterStream يستدعيها مع كل emission من المصدر، وجلب وثيقة
  /// المستخدم في كل مرة كان يضيف زمن استجابة ملحوظ قبل ظهور أي محتوى.
  Set<String>? _networkCache;
  String? _networkCacheUid;
  DateTime? _networkCacheAt;
  static const Duration _networkTtl = Duration(seconds: 20);

  Future<Set<String>> _myNetworkIds() async {
    final uid = _myUid;
    if (uid == null) return const {};
    final cached = _networkCache;
    final cachedAt = _networkCacheAt;
    if (cached != null &&
        _networkCacheUid == uid &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _networkTtl) {
      return cached;
    }
    try {
      final me = await _firestore.streamUserData(uid).first;
      final network = {uid, ...me.following, ...me.friends};
      _networkCache = network;
      _networkCacheUid = uid;
      _networkCacheAt = DateTime.now();
      return network;
    } catch (e) {
      debugPrint('ContentVisibility: failed to load network: $e');
      return {uid};
    }
  }

  final Map<String, bool> _notifyCache = {};

  /// هل يمكنني رؤية محتوى هذا المؤلف؟ (شبكة فقط — لا استثناء للعامة)
  Future<bool> canView(String authorId) async {
    final uid = _myUid;
    if (uid == null) return false;
    if (authorId == uid) return true;
    final network = await _myNetworkIds();
    return network.contains(authorId);
  }

  /// فلترة قائمة كاملة: تُبقي فقط محتوى شبكة العلاقات الخاصة بي.
  Future<List<T>> filterVisible<T>(
    List<T> items, {
    required String Function(T) authorIdOf,
  }) async {
    final uid = _myUid;
    if (uid == null) return const [];
    final network = await _myNetworkIds();
    return items
        .where((item) => network.contains(authorIdOf(item)))
        .toList();
  }

  /// نسخة Stream من filterVisible — تُعيد الإصدار عند كل تحديث للمصدر.
  Stream<List<T>> filterStream<T>(
    Stream<List<T>> source, {
    required String Function(T) authorIdOf,
  }) async* {
    await for (final items in source) {
      yield await filterVisible(items, authorIdOf: authorIdOf);
    }
  }

  /// هل يجوز إرسال إشعار تفاعل إلى [targetUid] من المستخدم الحالي؟
  /// الحسابات الخاصة لا تستقبل تفاعلات إلا من متابعيها أو أصدقائها.
  /// استثناءات (طلبات الصداقة/المتابعة/الرسائل) لا تمر من هنا.
  Future<bool> canNotifyUser(String targetUid) async {
    final actorId = _myUid;
    if (actorId == null) return false;
    if (actorId == targetUid) return true;

    final cached = _notifyCache[targetUid];
    if (cached != null) return cached;

    bool allowed = true;
    try {
      final data = await _firestore.getPublicUserProfileData(targetUid);
      if (data == null) {
        allowed = true; // fail-open
      } else {
        // الإشعارات مقتصرة على شبكة العلاقات: من هم في
        // متابعي المستلم أو أصدقائه — لا إشعار من أي غريب
        final followers = (data['followers'] as List?) ?? const [];
        final friends = (data['friends'] as List?) ?? const [];
        final inNetwork =
            followers.contains(actorId) || friends.contains(actorId);
        // الحسابات الخاصة لا تستقبل إشعارات من الغرباء أبداً.
        // للحسابات العامة يُحترم إعداد "إشعارات من غير الأصدقاء":
        // مفعّل (الافتراضي) = يُسمح للغرباء، معطّل = شبكة العلاقات فقط.
        final isPrivate = data['isPrivate'] == true;
        final allowNonFriends = data['notificationsFromNonFriends'] ?? true;
        allowed = inNetwork || (!isPrivate && allowNonFriends == true);
      }
    } catch (e) {
      debugPrint('ContentVisibility: notify check failed: $e');
      allowed = true; // fail-open
    }
    _notifyCache[targetUid] = allowed;
    return allowed;
  }

  /// إبطال الكاش (مثلاً بعد تغيير إعدادات الخصوصية أو متابعة/إلغاء).
  void invalidate() {
    _notifyCache.clear();
    _networkCache = null;
    _networkCacheUid = null;
    _networkCacheAt = null;
  }
}
