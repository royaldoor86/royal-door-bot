import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'firestore_service.dart';

/// يتحكم في رؤية المحتوى الاجتماعي (ريلز / قصص / منشورات) حسب الخصوصية:
///
/// - صاحب المحتوى يرى كل شيء خاص به.
/// - من أتابعك أو كان صديقك (أنت موجود في following/friends الخاصة بك)
///   يرى كل محتواك — حتى لو كان حسابك خاصاً.
/// - الغرباء يرون فقط المحتوى ذو privacy=general العام من الحسابات
///   غير الخاصة (isPrivate = false).
///
/// ملاحظة: هذه فلترة واجهة مستخدم. الإنفاذ الحقيقي للمستندات المفردة
/// يتم في firestore.rules (allow get)، وللإشعارات في Cloud Functions.
class ContentVisibilityService {
  ContentVisibilityService._();
  static final ContentVisibilityService instance = ContentVisibilityService._();

  final FirestoreService _firestore = FirestoreService();

  String? get _myUid => FirebaseAuth.instance.currentUser?.uid;

  /// network = أنا + من أتابعهم + أصدقائي — يُجلب طازجاً في كل استدعاء
  /// حتى تنعكس المتابعات/الصداقة الجديدة فوراً دون إعادة تشغيل.
  Future<Set<String>> _myNetworkIds() async {
    final uid = _myUid;
    if (uid == null) return const {};
    try {
      final me = await _firestore.streamUserData(uid).first;
      return {uid, ...me.following, ...me.friends};
    } catch (e) {
      debugPrint('ContentVisibility: failed to load network: $e');
      return {uid};
    }
  }

  final Map<String, bool> _isPrivateCache = {};
  final Map<String, bool> _notifyCache = {};

  /// هل حساب هذا المؤلف خاص؟ (مع كاش — تبديل الخصوصية نادر)
  Future<bool> _isPrivateAuthor(String authorId) async {
    final cached = _isPrivateCache[authorId];
    if (cached != null) return cached;
    try {
      final profiles = await _firestore.getPublicUserProfiles([authorId]);
      final isPrivate = profiles[authorId]?.isPrivate ?? false;
      _isPrivateCache[authorId] = isPrivate;
      return isPrivate;
    } catch (e) {
      debugPrint('ContentVisibility: profile lookup failed for $authorId: $e');
      return false; // fail-open: لا نُخفي محتوى عاماً بسبب خطأ شبكة
    }
  }

  /// هل يمكنني رؤية محتوى هذا المؤلف؟
  /// [isPublicContent] = هل خصوصية المحتوى نفسه public.
  Future<bool> canView(
    String authorId, {
    required bool isPublicContent,
  }) async {
    final uid = _myUid;
    if (uid == null) return false;
    if (authorId == uid) return true;
    final network = await _myNetworkIds();
    if (network.contains(authorId)) return true;
    if (!isPublicContent) return false;
    return !(await _isPrivateAuthor(authorId));
  }

  /// فلترة قائمة كاملة بكفاءة: جلب بروفايلات المؤلفين على دفعات (50/طلب).
  Future<List<T>> filterVisible<T>(
    List<T> items, {
    required String Function(T) authorIdOf,
    required bool Function(T) isPublicContentOf,
  }) async {
    final uid = _myUid;
    if (uid == null) return const [];
    final network = await _myNetworkIds();

    // المؤلفون غير المرتبطين بمحتوى عام — يحتاجون فحص isPrivate
    final needCheck = <String>{};
    for (final item in items) {
      final authorId = authorIdOf(item);
      if (authorId == uid ||
          network.contains(authorId) ||
          !isPublicContentOf(item)) {
        continue;
      }
      if (!_isPrivateCache.containsKey(authorId)) needCheck.add(authorId);
    }

    if (needCheck.isNotEmpty) {
      try {
        final profiles =
            await _firestore.getPublicUserProfiles(needCheck.toList());
        for (final id in needCheck) {
          _isPrivateCache[id] = profiles[id]?.isPrivate ?? false;
        }
      } catch (e) {
        debugPrint('ContentVisibility: batch profile lookup failed: $e');
      }
    }

    return items.where((item) {
      final authorId = authorIdOf(item);
      if (authorId == uid || network.contains(authorId)) return true;
      if (!isPublicContentOf(item)) return false;
      return _isPrivateCache[authorId] != true;
    }).toList();
  }

  /// نسخة Stream من filterVisible — تُعيد الإصدار عند كل تحديث للمصدر.
  Stream<List<T>> filterStream<T>(
    Stream<List<T>> source, {
    required String Function(T) authorIdOf,
    required bool Function(T) isPublicContentOf,
  }) async* {
    await for (final items in source) {
      yield await filterVisible(
        items,
        authorIdOf: authorIdOf,
        isPublicContentOf: isPublicContentOf,
      );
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
      } else if (data['isPrivate'] == true) {
        final isFriend = data['isFriend'] == true;
        final followers = (data['followers'] as List?) ?? const [];
        allowed = isFriend || followers.contains(actorId);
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
    _isPrivateCache.clear();
    _notifyCache.clear();
  }
}
