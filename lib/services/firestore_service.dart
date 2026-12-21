import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/user_model.dart';
import '../models/post_model.dart';
import '../models/story_model.dart';
import '../models/reel_model.dart';
import '../models/chat_model.dart';
import 'notifications_service.dart';
import 'content_moderation_service.dart';
import '../utils/social_text_parser.dart';
import '../models/privacy_model.dart';
import 'storage_service.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool _isValidId(String id) => id.isNotEmpty && !id.contains('{');

  static List<String> normalizeVisitedRoomIds(Map<String, dynamic>? data) {
    if (data == null) return [];

    final rawRooms = data['visitedRooms'] ?? data['joinedRooms'] ?? [];
    if (rawRooms is! List) return [];

    return rawRooms
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
  }

  Future<void> trackRoomVisit(
      {required String userId, required String roomId}) async {
    if (!_isValidId(userId) || !_isValidId(roomId)) return;

    try {
      await _db.collection('users').doc(userId).set({
        'visitedRooms': FieldValue.arrayUnion([roomId]),
        'lastRoomVisitAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      _handleError('trackRoomVisit', e);
    }
  }

  // --- آلية معالجة الأخطاء الذكية لإظهار روابط الفهارس ---
  void _handleError(String context, dynamic error) {
    final errorStr = error.toString();
    debugPrint("❌ Firestore Error [$context]: $errorStr");

    // استخراج الرابط إذا وجد (رابط إنشاء الفهرس)
    if (errorStr.contains("https://console.firebase.google.com")) {
      final RegExp urlRegExp =
          RegExp(r'https://console\.firebase\.google\.com/[^\s\n]+');
      final match = urlRegExp.firstMatch(errorStr);
      if (match != null) {
        debugPrint("\n🔗 [رابط إنشاء الفهرس المطلوب]:");
        debugPrint("👉 ${match.group(0)} 👈\n");
        debugPrint(
            "انقر على الرابط أعلاه لفتح صفحة Firebase وتفعيل البحث لهذا القسم.");
      }
    }
  }

  // --- نظام إدارة الأجهزة والحظر (Device Management) ---

  /// تسجيل أو تحديث بيانات جهاز المستخدم
  Future<void> registerUserDevice({
    required String userId,
    required String userName,
    required String deviceId,
    required String deviceName,
    required String deviceIp,
    String? userEmail,
    String? userPhone,
  }) async {
    try {
      final deviceRef =
          _db.collection('user_devices').doc("${userId}_$deviceId");
      await deviceRef.set({
        'userId': userId,
        'userName': userName,
        'userEmail': userEmail ?? '',
        'userPhone': userPhone ?? '',
        'deviceIp': deviceIp,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'lastLogin': FieldValue.serverTimestamp(),
        'isBanned': false,
      }, SetOptions(merge: true));
    } catch (e) {
      _handleError("registerUserDevice", e);
    }
  }

  /// التحقق مما إذا كان الجهاز محظوراً
  Future<bool> isDeviceBanned(String deviceId, String deviceIp) async {
    try {
      // البحث في كولكشن الأجهزة المحظورة
      // ملاحظة: هذا الاستعلام قد يحتاج لـ Composite Index إذا أضفت orderBy
      final bannedByDoc = await _db
          .collection('banned_devices')
          .where('deviceId', isEqualTo: deviceId)
          .limit(1)
          .get();

      if (bannedByDoc.docs.isNotEmpty) return true;

      final bannedByIp = await _db
          .collection('banned_devices')
          .where('deviceIp', isEqualTo: deviceIp)
          .limit(1)
          .get();

      return bannedByIp.docs.isNotEmpty;
    } catch (e) {
      _handleError("isDeviceBanned", e);
      return false;
    }
  }

  /// حظر جهاز
  Future<void> banDevice({
    required String deviceId,
    required String deviceIp,
    required String userId,
    required String userName,
    required String reason,
    required String bannedBy,
  }) async {
    try {
      final batch = _db.batch();

      // 1. إضافة للجهاز المحظور
      final banRef = _db.collection('banned_devices').doc(deviceId);
      batch.set(banRef, {
        'deviceId': deviceId,
        'deviceIp': deviceIp,
        'userId': userId,
        'userName': userName,
        'reason': reason,
        'bannedBy': bannedBy,
        'timestamp': FieldValue.serverTimestamp(),
      });

      // 2. تحديث حالة الحظر في سجلات الأجهزة لجميع المستخدمين الذين استخدموا هذا الجهاز
      final matchingDevices = await _db
          .collection('user_devices')
          .where('deviceId', isEqualTo: deviceId)
          .get();

      for (var doc in matchingDevices.docs) {
        batch.update(doc.reference, {'isBanned': true});
      }

      await batch.commit();
    } catch (e) {
      _handleError("banDevice", e);
    }
  }

  /// فك حظر جهاز
  Future<void> unbanDevice(String deviceId) async {
    try {
      final batch = _db.batch();

      // 1. حذف من الأجهزة المحظورة
      batch.delete(_db.collection('banned_devices').doc(deviceId));

      // 2. تحديث الحالة في user_devices
      final matchingDevices = await _db
          .collection('user_devices')
          .where('deviceId', isEqualTo: deviceId)
          .get();

      for (var doc in matchingDevices.docs) {
        batch.update(doc.reference, {'isBanned': false});
      }

      await batch.commit();
    } catch (e) {
      _handleError("unbanDevice", e);
    }
  }

  // --- نظام خبرة الغرف (Room EXP System) ---
  Future<void> increaseRoomExp(String roomId, int amount) async {
    if (!_isValidId(roomId)) return;
    final roomRef = _db.collection('rooms').doc(roomId);

    try {
      await _db.runTransaction((transaction) async {
        final roomSnap = await transaction.get(roomRef);
        if (!roomSnap.exists) return;

        final data = roomSnap.data()!;
        int currentExp = data['exp'] ?? 0;
        int currentLevel = data['level'] ?? 1;

        int newExp = currentExp + amount;
        int nextLevelThreshold =
            currentLevel * 10000; // شروط المستوى كما في الصورة

        if (newExp >= nextLevelThreshold) {
          transaction.update(roomRef, {
            'exp': newExp - nextLevelThreshold,
            'level': currentLevel + 1,
          });
        } else {
          transaction.update(roomRef, {'exp': newExp});
        }
      });
    } catch (e) {
      _handleError("increaseRoomExp", e);
    }
  }

  // --- نظام XP المستخدم من أنشطة الغرف ---
  static const int MIC_CHAT_XP = 5; // كل ساعة
  static const int MESSAGE_XP = 1;
  static const int JOIN_SHARE_XP = 1;
  static const int GEM_GIFT_XP = 5;
  static const int COIN_GIFT_XP = 5;
  static const int THEME_PURCHASE_XP = 5;
  static const int BATTLE_WIN_XP = 5;
  static const int FAN_CLUB_JOIN_XP = 2;

  /// كسب XP عبر Cloud Function — السيرفر يطبق المصدر الثابت + مضاعف الامتياز + السقف اليومي
  static Future<void> _awardXP({
    required String source,
    int? count,
    int? amount,
    bool isGame = false,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('awardRoyalXP');
      await callable.call({
        'source': source,
        if (count != null) 'count': count,
        if (amount != null) 'amount': amount,
        'isGame': isGame,
      });
    } catch (e) {
      debugPrint('Error awarding XP ($source): $e');
    }
  }

  /// كسب XP من الدردشة على المايك
  static Future<void> earnMicChatXP(String roomId) =>
      _awardXP(source: 'mic_chat');

  /// كسب XP من إرسال رسائل
  static Future<void> earnMessageXP(String roomId) =>
      _awardXP(source: 'message');

  /// كسب XP من مشاركة الغرفة والانضمام
  static Future<void> earnJoinShareXP(String roomId) =>
      _awardXP(source: 'join_share');

  /// كسب XP من هدايا النقاط
  static Future<void> earnGemGiftXP(String roomId, int giftCount) =>
      _awardXP(source: 'gem_gift', count: giftCount);

  /// كسب XP من هدايا النجوم
  static Future<void> earnCoinGiftXP(String roomId, int giftCount) =>
      _awardXP(source: 'coin_gift', count: giftCount);

  /// كسب XP من الانضمام لنادي المعجبين
  static Future<void> earnFanClubJoinXP(String roomId) =>
      _awardXP(source: 'fan_club');

  /// كسب XP من شراء موضوع للغرفة
  static Future<void> earnThemePurchaseXP(String roomId) =>
      _awardXP(source: 'theme_purchase');

  /// كسب XP من الفوز بالمعركة (مضاعف game_exp)
  static Future<void> earnBattleWinXP(String roomId) =>
      _awardXP(source: 'battle_win', isGame: true);

  /// كسب XP عام (للاستخدام في الأنشطة المخصصة) — السيرفر يحد المبلغ بـ 100 لكل استدعاء
  static Future<void> earnXP(String roomId, int xpAmount) =>
      _awardXP(source: 'custom', amount: xpAmount);

  /// مكافأة إكمال الملف الشخصي — مرة واحدة فقط (السيرفر يفرض العلم)
  static Future<void> earnProfileCompleteXP() =>
      _awardXP(source: 'profile_complete');

  // --- المستخدمون ---
  Future<UserModel?> getUserByRoyalId(String royalId) async {
    final normalizedId = royalId.trim();
    if (normalizedId.isEmpty || FirebaseAuth.instance.currentUser == null) {
      return null;
    }

    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('searchUserByRoyalId')
        .call({'query': normalizedId});
    final response = result.data;
    if (response is! Map ||
        response['uid'] is! String ||
        response['profile'] is! Map) {
      return null;
    }

    final profile = Map<String, dynamic>.from(response['profile'] as Map);
    return UserModel.fromMap(profile, response['uid'] as String);
  }

  /// جلب ملفات تعريف عامة لمستخدمين آخرين عبر Cloud Function
  /// (قراءة docs/users مباشرة مقيّدة بالمالك/الأدمن فقط)
  Future<Map<String, UserModel>> getPublicUserProfiles(
      List<String> uids) async {
    final unique = uids
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty && u.length <= 128)
        .toSet()
        .toList();
    if (unique.isEmpty || FirebaseAuth.instance.currentUser == null) {
      return {};
    }

    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('getPublicUserProfiles');
    final result = <String, UserModel>{};
    for (var i = 0; i < unique.length; i += 50) {
      final chunk =
          unique.sublist(i, i + 50 > unique.length ? unique.length : i + 50);
      final response = await callable.call({'uids': chunk});
      final data = response.data;
      if (data is! Map || data['profiles'] is! Map) continue;
      final profiles = data['profiles'] as Map;
      for (final entry in profiles.entries) {
        final uid = entry.key.toString();
        final profile = entry.value;
        if (profile is Map) {
          result[uid] =
              UserModel.fromMap(Map<String, dynamic>.from(profile), uid);
        }
      }
    }
    return result;
  }

  /// نفس getPublicUserProfile لكن تُرجع الخريطة الخام (لمن يحتاج حقولاً خارج UserModel)
  Future<Map<String, dynamic>?> getPublicUserProfileData(String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty || FirebaseAuth.instance.currentUser == null) {
      return null;
    }
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('getPublicUserProfiles')
        .call({
      'uids': [trimmed]
    });
    final data = result.data;
    if (data is! Map || data['profiles'] is! Map) return null;
    final profile = (data['profiles'] as Map)[trimmed];
    if (profile is! Map) return null;
    return Map<String, dynamic>.from(profile);
  }

  /// جلب المعرض العام (شارات + مركبات) لمستخدم آخر عبر Cloud Function
  Future<Map<String, List<Map<String, dynamic>>>> getPublicUserShowcase(
      String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty || FirebaseAuth.instance.currentUser == null) {
      return {'badges': [], 'vehicles': []};
    }
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('getPublicUserShowcase')
        .call({'uid': trimmed});
    final data = response.data;
    List<Map<String, dynamic>> toList(dynamic v) => v is List
        ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    if (data is! Map) return {'badges': [], 'vehicles': []};
    return {
      'badges': toList(data['badges']),
      'vehicles': toList(data['vehicles']),
    };
  }

  Future<UserModel?> getPublicUserProfile(String uid) async {
    final trimmed = uid.trim();
    if (trimmed.isEmpty || FirebaseAuth.instance.currentUser == null) {
      return null;
    }
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('getPublicUserProfiles')
        .call({
      'uids': [trimmed]
    });
    final data = result.data;
    if (data is! Map || data['profiles'] is! Map) return null;
    final profile = (data['profiles'] as Map)[trimmed];
    if (profile is! Map) return null;
    return UserModel.fromMap(Map<String, dynamic>.from(profile), trimmed);
  }

  Future<Map<String, dynamic>?> getUserData(String uid) async {
    if (!_isValidId(uid)) return null;
    final doc = await _db.collection('users').doc(uid).get();
    return doc.data();
  }

  /// حقول تتحدث كل ~دقيقة (presence/watch_minutes/session) ولا تؤثر
  /// على واجهة المستخدم — استبعادها من المقارنة يمنع rebuild كامل للصفحة
  /// (وومضة إعادة اشتراك الـ streams) دون أن نخفي أي تغيير حقيقي.
  static const Set<String> _volatileUserFields = {
    'lastSeen',
    'lastActive',
    'last_active_at',
    'watch_minutes',
    'isOnline',
  };

  static Object? _canonUserValue(Object? v) {
    if (v is Timestamp) return v.toDate().millisecondsSinceEpoch;
    if (v is DateTime) return v.millisecondsSinceEpoch;
    if (v is GeoPoint) return '${v.latitude},${v.longitude}';
    if (v is DocumentReference) return v.path;
    if (v is Map) {
      final entries = v.entries
          .map((e) => MapEntry(e.key.toString(), _canonUserValue(e.value)))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      return Map.fromEntries(entries);
    }
    if (v is Iterable) return v.map(_canonUserValue).toList();
    return v;
  }

  static bool _userRawEquals(
      Map<String, dynamic>? a, Map<String, dynamic>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    String canon(Map<String, dynamic> m) {
      final copy = Map<String, dynamic>.from(m)
        ..removeWhere((k, _) => _volatileUserFields.contains(k));
      return jsonEncode(_canonUserValue(copy));
    }

    return canon(a) == canon(b);
  }

  Stream<UserModel> streamUserData(String uid) {
    if (!_isValidId(uid)) return const Stream.empty();
    return _db
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((snap) => snap.data() ?? <String, dynamic>{})
        .distinct(_userRawEquals)
        .map((data) => UserModel.fromMap(data, uid));
  }

  /// بث ملف عام لمستخدم آخر عبر Cloud Function (للقوائم والعروض).
  /// لا يُصدر شيئاً إذا لم يوجد المستخدم أو كان محظوراً/معطلاً.
  Stream<UserModel> streamPublicUserData(String uid) {
    if (!_isValidId(uid)) return const Stream.empty();
    return Stream.fromFuture(getPublicUserProfile(uid))
        .where((u) => u != null)
        .cast<UserModel>();
  }

  Future<void> saveUser(UserModel user) async {
    if (!_isValidId(user.uid)) return;

    // منع الكتابة العرضية للآيدي إذا كان موجوداً مسبقاً في السيرفر
    // نقوم بحذف الحقل من الخريطة المرسلة لضمان عدم الكتابة فوق الآيدي المخصص
    final data = user.toMap();

    // إذا كان المستخدم يملك آيدي بالفعل، لا نرسله في عمليات التحديث العادية
    // الآيدي يتغير فقط عبر العمليات المخصصة (شراء/منح)
    data.remove('royalId');
    data.remove('shortId');

    await _db
        .collection('users')
        .doc(user.uid)
        .set(data, SetOptions(merge: true));
  }

  /// تحديث قائمة الشركاء المقربين المعروضة علناً في البروفايل
  Future<void> updateUserPartners(String uid, List<String> partnerIds) async {
    if (!_isValidId(uid)) return;
    final cleaned = partnerIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty && id != uid)
        .toSet()
        .toList();
    await updateSingleField(uid, 'partners', cleaned);
  }

  Future<void> updateSingleField(
      String uid, String field, dynamic value) async {
    if (!_isValidId(uid)) return;
    await _db.collection('users').doc(uid).update({field: value});
  }

  // --- نظام الإشعارات ---
  Future<void> sendUserNotification({
    required String toUid,
    required String fromUid,
    required String type,
    required Map<String, dynamic> data,
  }) async {
    if (!_isValidId(toUid) || !_isValidId(fromUid)) return;
    final notif = {
      'to': toUid,
      'from': fromUid,
      'type': type,
      'data': data,
      'read': false,
      'timestamp': FieldValue.serverTimestamp(),
    };
    await _db.collection('notifications').add(notif);
    await _db
        .collection('users')
        .doc(toUid)
        .collection('notifications')
        .add(notif);
  }

  // --- الدردشة ---
  Stream<List<ChatRoomModel>> streamChatRooms(String userId) {
    if (!_isValidId(userId)) return Stream.value([]);
    return _db
        .collection('chatRooms')
        .where('participants', arrayContains: userId)
        .orderBy('lastMessageTime', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ChatRoomModel.fromMap(doc.data(), doc.id))
            .toList());
  }

  Stream<List<MessageModel>> streamMessages(String roomId,
      {int limit = 20, String? userId}) {
    if (!_isValidId(roomId)) return Stream.value([]);
    return _db
        .collection('chatRooms')
        .doc(roomId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs
                .map((doc) => MessageModel.fromMap(doc.data(), doc.id))
                .where((msg) {
              // إخفاء الرسائل المنتهية (الرسائل المختفية)
              final exp = msg.expiresAt;
              if (exp != null && exp.isBefore(DateTime.now())) return false;
              // Filter out messages deleted for the current user
              if (userId != null && msg.deletedFor != null) {
                return !msg.deletedFor!.contains(userId);
              }
              return true;
            }).toList());
  }

  // --- تحسينات المحادثات العالمية ---

  // دالة الإرسال الأساسية (تم تحسينها لدعم الردود وتحديث بيانات الغرفة وإرسال الإشعارات)
  Future<void> sendMessage(String roomId, MessageModel message) async {
    if (!_isValidId(roomId)) return;
    if (message.text.trim().isNotEmpty) {
      final moderation = ContentModerationService.validateText(message.text);
      if (!moderation.allowed) {
        throw StateError(moderation.reason ?? 'المحتوى غير مسموح');
      }
    }
    final roomRef = _db.collection('chatRooms').doc(roomId);
    final msgRef = roomRef.collection('messages').doc();

    await msgRef.set(message.toMap());

    // تحديث بيانات الغرفة (آخر رسالة، التوقيت)
    try {
      await roomRef.update({
        'lastMessage': message.type == MessageType.image
            ? '📷 صورة'
            : message.type == MessageType.audio
                ? '🎤 رسالة صوتية'
                : message.text,
        'lastMessageTime': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      _handleError('updateChatRoomPreview', e);
    }

    earnMessageXP(roomId);

    // يتم إرسال إشعار الرسالة من Cloud Function عند إنشاء المستند.
  }

  Future<void> chargeChatMediaPoints(String userId, int cost) async {
    // الخصم يتم في السيرفر
    await FirebaseFunctions.instance
        .httpsCallable('chargeChatMedia')
        .call({'cost': cost});
  }

  Future<void> refundChatMediaPoints(String userId, int cost) async {
    // الاسترداد يتم في السيرفر — يطابق أحدث شحنة غير مستردة
    await FirebaseFunctions.instance.httpsCallable('refundChatMedia').call({});
  }

  Future<bool> claimRoyalLevelReward(String userId, int level) async {
    // الاستحقاق يتم في السيرفر
    final result = await FirebaseFunctions.instance
        .httpsCallable('claimLevelReward')
        .call({'level': level});
    return result.data?['success'] == true;
  }

  // 1. ميزة تحويل الرسائل (Forward) مع إشعار
  Future<void> forwardMessage(String originalRoomId, String messageId,
      String targetRoomId, String currentUserId) async {
    if (!_isValidId(originalRoomId) || !_isValidId(targetRoomId)) return;

    // جلب الرسالة الأصلية
    final originalDoc = await _db
        .collection('chatRooms')
        .doc(originalRoomId)
        .collection('messages')
        .doc(messageId)
        .get();

    if (!originalDoc.exists) return;
    final data = originalDoc.data()!;

    final message = MessageModel(
      id: '',
      senderId: currentUserId,
      text: data['text'] ?? '',
      type: MessageType.values.firstWhere(
        (e) => e.toString() == 'MessageType.${data['type']}',
        orElse: () => MessageType.text,
      ),
      imageUrl: data['imageUrl'],
      videoUrl: data['videoUrl'],
      audioUrl: data['audioUrl'],
      location: data['location'] != null
          ? (data['location'] as Map).map<String, double>((key, value) =>
              MapEntry(key.toString(), (value as num).toDouble()))
          : null,
      contactData: data['contactData'],
      timestamp: DateTime.now(),
      forwardedFrom: data['senderId'],
    );

    await sendMessage(targetRoomId, message);
  }

  // 2. تحديث حالة التواجد (Online/Last Seen)
  Future<void> updateUserStatus(String uid, bool isOnline) async {
    if (!_isValidId(uid)) return;
    await _db.collection('users').doc(uid).update({
      'isOnline': isOnline,
      'lastSeen': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markMessagesAsRead(String roomId, List<String> messageIds,
      {String? readerId}) async {
    if (!_isValidId(roomId)) return;
    final batch = _db.batch();
    for (final mid in messageIds) {
      batch.update(
          _db
              .collection('chatRooms')
              .doc(roomId)
              .collection('messages')
              .doc(mid),
          {'isRead': true});
    }
    if (readerId != null) {
      batch.update(_db.collection('chatRooms').doc(roomId),
          {'unreadCounts.$readerId': 0});
    }
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      _handleError('markMessagesAsRead', e);
    }
  }

  Future<void> deleteConversation(String roomId, String userId) async {
    if (!_isValidId(roomId)) return;
    await _db.collection('chatRooms').doc(roomId).update({
      'participants': FieldValue.arrayRemove([userId]),
    });
  }

  Future<void> clearChatMessages(String roomId) async {
    final messages = await _db
        .collection('chatRooms')
        .doc(roomId)
        .collection('messages')
        .get();
    final batch = _db.batch();
    for (var doc in messages.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  Future<void> setTypingStatus(String roomId, String userId, bool isTyping) {
    return _db
        .collection('chatRooms')
        .doc(roomId)
        .update({'typingStatus.$userId': isTyping});
  }

  // دالة الحذف المتقدمة (للجميع vs من عندي فقط)
  Future<void> deleteMessage(String roomId, String messageId,
      {String? userId, bool deleteForEveryone = true}) async {
    final msgRef = _db
        .collection('chatRooms')
        .doc(roomId)
        .collection('messages')
        .doc(messageId);

    if (deleteForEveryone) {
      // حذف للجميع: استبدال المحتوى بـ "تم الحذف" للحفاظ على تسلسل المحادثة (WhatsApp Style)
      await msgRef.update({
        'isDeleted': true,
        'text': '🚫 تم حذف هذه الرسالة',
        'type': 'text', // تحويل النوع لنص
        'imageUrl': FieldValue.delete(), // حذف المرفقات إن وجدت
        'videoUrl': FieldValue.delete(),
        'audioUrl': FieldValue.delete(),
        'voiceUrl': FieldValue.delete(),
        'giftName': FieldValue.delete(),
        'reactions': {}, // مسح التفاعلات
      });
    } else {
      // حذف من عندي فقط: إضافة المستخدم لقائمة الإخفاء
      if (userId != null) {
        await msgRef.update({
          'deletedFor': FieldValue.arrayUnion([userId])
        });
      }
    }
  }

  Future<void> updateMessageText(
      String roomId, String messageId, String newText) {
    return _db
        .collection('chatRooms')
        .doc(roomId)
        .collection('messages')
        .doc(messageId)
        .update({'text': newText, 'editedAt': FieldValue.serverTimestamp()});
  }

  Future<void> addReaction(
      String roomId, String messageId, String userId, String emoji) async {
    await _db
        .collection('chatRooms')
        .doc(roomId)
        .collection('messages')
        .doc(messageId)
        .update({'reactions.$userId': emoji});

    // إرسال إشعار بالتفاعل
    try {
      final roomSnap = await _db.collection('chatRooms').doc(roomId).get();
      if (roomSnap.exists) {
        final roomData = roomSnap.data()!;
        final List<String> participants =
            List<String>.from(roomData['participants'] ?? []);

        final senderDoc = await _db.collection('users').doc(userId).get();
        final senderName = senderDoc.data()?['name'] ?? 'مستخدم ملكي';

        for (final recipientUid in participants) {
          if (recipientUid == userId) continue;
          NotificationsService.sendPushNotification({
            'targetUid': recipientUid,
            'title': senderName,
            'body': 'تفاعل بـ $emoji على الرسالة',
            'type': 'reaction',
          });
        }
      }
    } catch (e) {
      _handleError("addReactionNotification", e);
    }
  }

  Future<void> togglePinChatMessage(
      String roomId, String messageId, bool pin) async {
    if (!_isValidId(roomId)) return;
    final batch = _db.batch();
    final roomRef = _db.collection('chatRooms').doc(roomId);
    final msgRef = roomRef.collection('messages').doc(messageId);

    batch.update(msgRef, {'isPinned': pin});

    if (pin) {
      batch.update(roomRef, {
        'pinnedMessages': FieldValue.arrayUnion([messageId])
      });
    } else {
      batch.update(roomRef, {
        'pinnedMessages': FieldValue.arrayRemove([messageId])
      });
    }
    await batch.commit();
  }

  Future<void> updateChatWallpaper(String roomId, String wallpaperUrl) {
    return _db
        .collection('chatRooms')
        .doc(roomId)
        .update({'wallpaperUrl': wallpaperUrl});
  }

  Future<void> manageGroupMember(
      String roomId, String userId, bool isAdding) async {
    if (isAdding) {
      await _db.collection('chatRooms').doc(roomId).update({
        'participants': FieldValue.arrayUnion([userId])
      });
    } else {
      await _db.collection('chatRooms').doc(roomId).update({
        'participants': FieldValue.arrayRemove([userId])
      });
    }
  }

  // --- إدارة المجموعات (Group Management) ---

  /// إنشاء مجموعة جديدة مع الأعضاء الاختياريين — يعيد معرف الغرفة
  Future<String> createGroupChat({
    required String name,
    String? description,
    String? imageUrl,
    required List<String> memberIds,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || name.trim().isEmpty) {
      throw StateError('بيانات المجموعة غير مكتملة');
    }
    final allMembers = {uid, ...memberIds}.toList();
    final ref = _db.collection('chatRooms').doc();

    await ref.set({
      'groupName': name.trim(),
      'groupDescription': description?.trim() ?? '',
      'groupImage': imageUrl,
      'isGroup': true,
      'participants': allMembers,
      'admins': [uid],
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': 'تم إنشاء المجموعة 👥',
      'lastMessageTime': FieldValue.serverTimestamp(),
      'unreadCounts': {for (final id in allMembers) id: 0},
      'mutedBy': <String, bool>{},
      'typingStatus': <String, bool>{},
    });

    await addGroupSystemMessage(ref.id, 'أنشأ المجموعة', uid);
    return ref.id;
  }

  /// رسالة نظام داخل المجموعة (انضم/غادر/ترقية...)
  Future<void> addGroupSystemMessage(
      String roomId, String text, String actorId) async {
    if (!_isValidId(roomId)) return;
    final message = MessageModel(
      id: '',
      senderId: actorId,
      text: text,
      timestamp: DateTime.now(),
      type: MessageType.text,
      isSystem: true,
    );
    await _db
        .collection('chatRooms')
        .doc(roomId)
        .collection('messages')
        .add(message.toMap());
  }

  /// تحديث اسم/وصف/صورة المجموعة (للأدمن فقط من الواجهة)
  Future<void> updateGroupInfo(String roomId,
      {String? name, String? description, String? imageUrl}) async {
    if (!_isValidId(roomId)) return;
    final data = <String, dynamic>{};
    if (name != null) data['groupName'] = name.trim();
    if (description != null) data['groupDescription'] = description.trim();
    if (imageUrl != null) data['groupImage'] = imageUrl;
    if (data.isEmpty) return;
    await _db.collection('chatRooms').doc(roomId).update(data);
  }

  /// ترقية عضو لأدمن أو تخفيضه لعضو
  Future<void> setGroupAdmin(
      String roomId, String userId, bool promote) async {
    if (!_isValidId(roomId) || !_isValidId(userId)) return;
    await _db.collection('chatRooms').doc(roomId).update({
      'admins': promote
          ? FieldValue.arrayUnion([userId])
          : FieldValue.arrayRemove([userId]),
    });
  }

  /// كتم/إلغاء كتم إشعارات المجموعة لهذا المستخدم فقط
  Future<void> setGroupMuted(
      String roomId, String userId, bool muted) async {
    if (!_isValidId(roomId) || !_isValidId(userId)) return;
    await _db.collection('chatRooms').doc(roomId).update({
      'mutedBy.$userId': muted,
    });
  }

  /// حذف المجموعة نهائياً — يحذف الرسائل ثم وثيقة الغرفة
  Future<void> deleteGroupChat(String roomId) async {
    if (!_isValidId(roomId)) return;
    final roomRef = _db.collection('chatRooms').doc(roomId);
    try {
      final messages = await roomRef.collection('messages').get();
      for (var batch = _db.batch(), i = 0; i < messages.docs.length; i++) {
        batch.delete(messages.docs[i].reference);
        if (i % 400 == 399 || i == messages.docs.length - 1) {
          await batch.commit();
          batch = _db.batch();
        }
      }
    } catch (_) {
      // بعض الرسائل قد تُرفض قواعدها — حذف وثيقة الغرفة يكفي
      // لإخفائها عن الجميع (الرسائل اليتيمة غير قابلة للقراءة)
    }
    await roomRef.delete();
  }

  /// إرسال هدية داخل مجموعة — المستلم عضو محدد تستلمه الرصيد فعلياً
  Future<void> sendGroupGift({
    required String roomId,
    required String senderId,
    required String receiverId,
    required String receiverName,
    required Map<String, dynamic> gift,
    String? currency,
    int? price,
  }) async {
    await sendMessage(
        roomId,
        MessageModel(
          id: '',
          senderId: senderId,
          text: currency == 'stars' ? '⭐ هدية' : '🍎 هدية',
          type: MessageType.gift,
          giftId: gift['id']?.toString(),
          giftName: gift['name']?.toString(),
          giftImage: gift['imageUrl']?.toString(),
          giftPrice: price,
          giftType: gift['giftType']?.toString() ?? gift['type']?.toString(),
          giftReceiverId: receiverId,
          giftReceiverName: receiverName,
          timestamp: DateTime.now(),
        ));
  }

  // --- الأصدقاء والمتابعة ---
  Stream<List<Map<String, dynamic>>> streamFriendRequests(String userId) {
    return _db
        .collection('friendRequests')
        .where('receiverId', isEqualTo: userId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snap) =>
            snap.docs.map((doc) => {...doc.data(), 'id': doc.id}).toList());
  }

  Future<void> sendFriendRequest(String senderId, String receiverId) async {
    // منع تكرار الطلبات لنفس الثنائية (كان .add() ينشئ وثائق مكررة
    // فتختل أعداد الأصدقاء)
    final existing = await _db
        .collection('friendRequests')
        .where('senderId', isEqualTo: senderId)
        .where('receiverId', isEqualTo: receiverId)
        .get();
    final reverse = await _db
        .collection('friendRequests')
        .where('senderId', isEqualTo: receiverId)
        .where('receiverId', isEqualTo: senderId)
        .get();
    final hasActive = [...existing.docs, ...reverse.docs].any((d) =>
        d.data()['status'] != 'rejected' && d.data()['status'] != 'cancelled');
    if (hasActive) return;

    await _db.collection('friendRequests').add({
      'senderId': senderId,
      'receiverId': receiverId,
      'status': 'pending',
      'timestamp': FieldValue.serverTimestamp(),
    });
    // مكافأة طلب الصداقة
    await _rewardSocialAction(
        userId: senderId, actionType: 'friend_request', targetId: receiverId);
  }

  Future<void> acceptFriendRequest(
      String requestId, String senderId, String receiverId) async {
    try {
      // التحقق من صحة المعرفات
      if (requestId.isEmpty || senderId.isEmpty || receiverId.isEmpty) {
        debugPrint(
            'Invalid IDs provided: requestId=$requestId, senderId=$senderId, receiverId=$receiverId');
        throw Exception('Invalid IDs provided');
      }

      // التحقق من وجود طلب الصداقة
      final requestDoc =
          await _db.collection('friendRequests').doc(requestId).get();
      if (!requestDoc.exists) {
        debugPrint('Friend request not found: $requestId');
        throw Exception('Friend request not found');
      }

      final requestData = requestDoc.data() as Map<String, dynamic>;
      debugPrint('Friend request data: $requestData');

      if (requestData['status'] != 'pending') {
        debugPrint(
            'Friend request is not pending, status: ${requestData['status']}');
        throw Exception('Friend request is not pending');
      }

      // التحقق من أن الـ senderId و receiverId في الطلب يطابقون المعاملات
      final actualSenderId = requestData['senderId'];
      final actualReceiverId = requestData['receiverId'];

      if (actualSenderId != senderId || actualReceiverId != receiverId) {
        debugPrint(
            'ID mismatch: expected sender=$actualSenderId, receiver=$actualReceiverId, got sender=$senderId, receiver=$receiverId');
        // استخدام المعرفات الفعلية من الطلب
        senderId = actualSenderId;
        receiverId = actualReceiverId;
      }

      final batch = _db.batch();
      batch.update(_db.collection('friendRequests').doc(requestId),
          {'status': 'accepted', 'acceptedAt': FieldValue.serverTimestamp()});
      batch.update(_db.collection('users').doc(senderId), {
        'friends': FieldValue.arrayUnion([receiverId])
      });
      batch.update(_db.collection('users').doc(receiverId), {
        'friends': FieldValue.arrayUnion([senderId])
      });
      await batch.commit();

      debugPrint(
          'Friend request accepted successfully: $requestId, sender=$senderId, receiver=$receiverId');
    } catch (e) {
      debugPrint('Error accepting friend request: $e');
      rethrow;
    }
  }

  Future<void> rejectFriendRequest(String requestId) async {
    try {
      if (requestId.isEmpty) {
        throw Exception('Invalid request ID');
      }

      await _db
          .collection('friendRequests')
          .doc(requestId)
          .update({'status': 'rejected'});

      debugPrint('Friend request rejected successfully: $requestId');
    } catch (e) {
      debugPrint('Error rejecting friend request: $e');
      rethrow;
    }
  }

  Future<void> cancelFriendRequest(String requestId) async {
    await _db.collection('friendRequests').doc(requestId).delete();
  }

  Future<Map<String, dynamic>> getFriendshipState(
      String currentUid, String otherUid) async {
    final userDoc = await _db.collection('users').doc(currentUid).get();
    final friends =
        (userDoc.data()?['friends'] as List?)?.whereType<String>().toList() ??
            <String>[];

    if (friends.contains(otherUid)) {
      return {'status': 'friends', 'requestId': null};
    }

    final pendingSent = await _db
        .collection('friendRequests')
        .where('senderId', isEqualTo: currentUid)
        .where('receiverId', isEqualTo: otherUid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();

    if (pendingSent.docs.isNotEmpty) {
      return {'status': 'pending', 'requestId': pendingSent.docs.first.id};
    }

    final pendingIncoming = await _db
        .collection('friendRequests')
        .where('senderId', isEqualTo: otherUid)
        .where('receiverId', isEqualTo: currentUid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();

    if (pendingIncoming.docs.isNotEmpty) {
      return {'status': 'incoming', 'requestId': pendingIncoming.docs.first.id};
    }

    return {'status': 'none', 'requestId': null};
  }

  // --- نظام المكافآت الاجتماعية (Social Rewards System) ---
  Future<void> _rewardSocialAction({
    required String userId,
    required String actionType, // 'like', 'friend_request', 'follow'
    String? targetId,
  }) async {
    if (!_isValidId(userId)) return;

    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('awardSocialReward');
      final result = await callable.call({
        'actionType': actionType,
        if (targetId != null) 'targetId': targetId,
      });
      final data = result.data;
      if (data is! Map || data['success'] != true) return;

      await NotificationsService.sendExtendedNotification(
        userId: userId,
        type: NotificationType.general,
        title: 'مكافأة اجتماعية',
        body: (data['message'] as String?) ?? 'حصلت على مكافأة اجتماعية!',
        enablePush: true,
      );
    } catch (e) {
      _handleError("_rewardSocialAction", e);
    }
  }

  Future<void> toggleFollow(String currentUid, String targetUid) async {
    if (currentUid == targetUid) return;
    final targetRef = _db.collection('users').doc(targetUid);
    final currentRef = _db.collection('users').doc(currentUid);
    // قراءة وثيقة الهدف مقيّدة بالقواعد — نعتمد على حقل following في وثيقة
    // المستخدم نفسه لمعرفة حالة المتابعة ثم نزامن الوثيقتين
    final selfDoc = await currentRef.get();
    final following = List<String>.from(selfDoc.data()?['following'] ?? []);
    if (following.contains(targetUid)) {
      await targetRef.update({
        'followers': FieldValue.arrayRemove([currentUid])
      });
      await currentRef.update({
        'following': FieldValue.arrayRemove([targetUid])
      });
    } else {
      await targetRef.update({
        'followers': FieldValue.arrayUnion([currentUid])
      });
      await currentRef.update({
        'following': FieldValue.arrayUnion([targetUid])
      });
      // مكافأة المتابعة
      await _rewardSocialAction(
          userId: currentUid, actionType: 'follow', targetId: targetUid);
    }
  }

  Future<void> blockUser(String currentUid, String targetUid) async {
    final userRef = _db.collection('users').doc(currentUid);
    await userRef.update({
      'blockedUsers': FieldValue.arrayUnion([targetUid])
    });
    await userRef.collection('blockedUsers').doc(targetUid).set({
      'blockedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> unblockUser(String currentUid, String targetUid) async {
    final userRef = _db.collection('users').doc(currentUid);
    await userRef.update({
      'blockedUsers': FieldValue.arrayRemove([targetUid])
    });
    await userRef.collection('blockedUsers').doc(targetUid).delete();
  }

  // --- نظام البلاغات (UGC Compliance) ---
  Future<void> reportEntity({
    required String reporterId,
    required String targetId,
    required String type, // 'user', 'post', 'room'
    required String reason,
    String? content,
  }) async {
    await _db.collection('reports').add({
      'reporterId': reporterId,
      'targetId': targetId,
      'type': type,
      'reason': reason,
      'content': content,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'new',
    });
  }

  // --- الغرف ---
  Future<String> createRoom(
      {required String ownerId,
      required String roomName,
      String? roomImage,
      String? roomBackground,
      int? maxSeats}) async {
    final ref = _db.collection('rooms').doc();

    // تحديد نمط المايكات بناءً على العدد
    String micMode = '4-4';
    int finalMaxSeats = maxSeats ?? 8;

    if (finalMaxSeats > 8) {
      micMode = 'grid'; // النمط الشبكي للغرف الكبيرة
    }

    await ref.set({
      'ownerId': ownerId,
      'name': roomName,
      'image': roomImage ?? 'assets/images/room_party.jpg',
      'backgroundImage': roomBackground ?? 'assets/images/room_love.jpg',
      'createdAt': FieldValue.serverTimestamp(),
      'maxSeats': finalMaxSeats,
      'level': 1,
      'exp': 0,
      'micMode': micMode,
      'requireMicApproval':
          true, // تفعيل طلب الموافقة افتراضياً لضمان الاحترافية
      'muteChat': false,
      'mutePublic': false,
      'adminOnlyMic': false,
      'lockedSeats': [],
      'moderators': [],
    });
    return ref.id;
  }

  // --- المنشورات (اليوميات) ---
  Stream<List<PostModel>> streamUserPosts(String userId) {
    return _db
        .collection('posts')
        .where('authorId', isEqualTo: userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => PostModel.fromMap(doc.data(), doc.id))
            .toList());
  }

  Stream<List<PostModel>> streamPostsFromAuthors(List<String> uids,
      {int perBatchLimit = 50, int maxResults = 200}) {
    if (uids.isEmpty) return Stream.value([]);

    final batches = <List<String>>[];
    for (var i = 0; i < uids.length; i += 10) {
      batches.add(uids.sublist(i, i + 10 > uids.length ? uids.length : i + 10));
    }

    if (batches.length == 1) {
      return _db
          .collection('posts')
          .where('authorId', whereIn: batches.first)
          .where('privacy', isEqualTo: 'public')
          .orderBy('createdAt', descending: true)
          .limit(perBatchLimit)
          .snapshots()
          .handleError((error) {
        debugPrint('Error in streamPostsFromAuthors: $error');
      }).map((snap) => snap.docs
              .map((doc) => PostModel.fromMap(doc.data(), doc.id))
              .take(maxResults)
              .toList());
    }

    final latestBatchResults = List<List<PostModel>>.filled(batches.length, []);
    final subscriptions = <StreamSubscription<List<PostModel>>>[];
    final controller = StreamController<List<PostModel>>.broadcast(
      onListen: () {},
      onCancel: () async {
        await Future.wait(subscriptions.map((s) => s.cancel()));
      },
    );

    for (var batchIndex = 0; batchIndex < batches.length; batchIndex++) {
      final batch = batches[batchIndex];
      Query<Map<String, dynamic>> batchQuery = _db
          .collection('posts')
          .where('authorId', whereIn: batch)
          .where('privacy', isEqualTo: 'public')
          .orderBy('createdAt', descending: true)
          .limit(perBatchLimit);
      final sub = batchQuery.snapshots()
          .handleError((error) {
            debugPrint('Error in streamPostsFromAuthors batch: $error');
          })
          .map((snap) => snap.docs
              .map((doc) => PostModel.fromMap(doc.data(), doc.id))
              .toList())
          .listen((posts) {
            latestBatchResults[batchIndex] = posts;
            final merged = latestBatchResults.expand((list) => list).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            if (!controller.isClosed) {
              controller.add(merged.take(maxResults).toList());
            }
          }, onError: (error) {
            if (!controller.isClosed) controller.addError(error);
          });
      subscriptions.add(sub);
    }

    return controller.stream;
  }

  Future<PostModel?> getPostById(String postId) async {
    if (!_isValidId(postId)) return null;
    final doc = await _db.collection('posts').doc(postId).get();
    if (doc.exists) return PostModel.fromMap(doc.data()!, doc.id);
    return null;
  }

  Future<void> addPost(PostModel post) async {
    // نظام الرقابة الآلية البسيط (Automated Content Moderation)
    final bannedKeywords = ['سكس', 'جنس', 'مخدرات', 'قتل', 'إرهاب', 'تحرش'];
    bool isBanned = false;
    for (var word in bannedKeywords) {
      if (post.content.contains(word)) {
        isBanned = true;
        break;
      }
    }

    if (isBanned) {
      throw Exception(
          'عذراً، يحتوي منشورك على كلمات تخالف قوانين رويال دور الملكية 🛡️');
    }

    final map = post.toMap();
    map['hashtags'] = extractHashtags(post.content);
    await _db.collection('posts').add(map);

    // إشعار نشر اليوميات وإشعارات المنشن/الهاشتاق ستُرسَل من Cloud Functions
  }

  Future<void> toggleLike(String postId, String userId) async {
    final ref = _db.collection('posts').doc(postId);
    final doc = await ref.get();
    final data = doc.data() ?? {};
    List likes = List.from(data['likes'] ?? []);
    if (likes.contains(userId)) {
      await ref.update({
        'likes': FieldValue.arrayRemove([userId])
      });
    } else {
      await ref.update({
        'likes': FieldValue.arrayUnion([userId])
      });
      // مكافأة الإعجاب بالمنشور
      await _rewardSocialAction(
          userId: userId, actionType: 'like', targetId: data['authorId']);
    }
  }

  Future<void> togglePinPost(String postId, bool pin) =>
      _db.collection('posts').doc(postId).update({'isPinned': pin});

  Future<void> deletePost(String postId) =>
      _db.collection('posts').doc(postId).delete();

  Future<void> updatePostContent(String postId, String content) =>
      _db.collection('posts').doc(postId).update({
        'content': content,
        'hashtags': extractHashtags(content),
      });

  Future<void> updatePost(String postId, Map<String, dynamic> data) =>
      _db.collection('posts').doc(postId).update(data);

  Stream<List<Map<String, dynamic>>> streamPostComments(String postId) {
    return _db
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((doc) => {...doc.data(), 'id': doc.id}).toList());
  }

  Future<void> addPostComment(
      String postId, String userId, String name, String pic, String text,
      {String? parentId, String? replyToName}) async {
    await _db
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .add({
      'userId': userId,
      'userName': name,
      'userPic': pic,
      'text': text,
      'createdAt': FieldValue.serverTimestamp(),
      'parentId': parentId,
      'replyToName': replyToName,
      'likes': [],
      'hashtags': extractHashtags(text),
    });

    // زيادة عداد التعليقات في المنشور
    await _db
        .collection('posts')
        .doc(postId)
        .update({'commentCount': FieldValue.increment(1)});

    // إشعارات المنشن/الهاشتاق ستُرسَل من Cloud Functions
  }

  Future<void> editPostComment(String postId, String commentId, String text) =>
      _db
          .collection('posts')
          .doc(postId)
          .collection('comments')
          .doc(commentId)
          .update({'text': text});

  Future<void> deletePostComment(String postId, String commentId) async {
    await _db
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .doc(commentId)
        .delete();
    // تقليل عداد التعليقات
    await _db
        .collection('posts')
        .doc(postId)
        .update({'commentCount': FieldValue.increment(-1)});
  }

  Future<void> togglePostCommentLike(
      String postId, String commentId, String userId) async {
    final ref = _db
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .doc(commentId);
    final doc = await ref.get();
    List likes = List.from(doc.data()?['likes'] ?? []);
    likes.contains(userId)
        ? await ref.update({
            'likes': FieldValue.arrayRemove([userId])
          })
        : await ref.update({
            'likes': FieldValue.arrayUnion([userId])
          });
  }

  // --- القصص (Stories) ---
  Stream<List<StoryModel>> streamStories() {
    return _db
        .collection('stories')
        .where('createdAt',
            isGreaterThan: DateTime.now().subtract(const Duration(hours: 24)))
        .where('privacy', isEqualTo: 'public')
        .snapshots()
        .handleError((error) {
      _handleError("streamStories", error);
    }).map((snap) {
      final list = snap.docs.map((doc) {
        final story = StoryModel.fromMap(doc.data(), doc.id);
        return story.copyWith(
            viewers: _visibleViewers(story.viewers, story.userId));
      }).toList();
      // ترتيب القصص برمجياً لتجنب الحاجة لـ Index مركب
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> addStory({
    required String userId,
    required String userName,
    required String userPic,
    String? imageUrl,
    String? videoUrl,
    String? imageStoragePath,
    String? videoStoragePath,
    String? postReference,
    String? postContent,
    String? postAuthorName,
    String? storyText,
    String? storyBackgroundColor,
    String? storyFilter,
  }) async {
    try {
      debugPrint('📝 Adding story for user: $userId');

      final storyData = {
        'userId': userId,
        'userName': userName,
        'userPic': userPic,
        'imageUrl': imageUrl,
        'videoUrl': videoUrl,
        'imageStoragePath': imageStoragePath,
        'videoStoragePath': videoStoragePath,
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt':
            Timestamp.fromDate(DateTime.now().add(const Duration(hours: 24))),
        'privacy': 'public',
        'viewers': <String>[],
        'likes': <String>[],
        'archivedBy': <String>[],
        'replyCount': 0,
      };

      // إضافة حقول مرجع المنشور إذا وجدت
      if (postReference != null) {
        storyData['postReference'] = postReference;
      }
      if (postContent != null) {
        storyData['postContent'] = postContent;
      }
      if (postAuthorName != null) {
        storyData['postAuthorName'] = postAuthorName;
      }

      // إضافة حقول القصة النصية إذا وجدت
      if (storyText != null) {
        storyData['storyText'] = storyText;
      }
      if (storyBackgroundColor != null) {
        storyData['storyBackgroundColor'] = storyBackgroundColor;
      }
      if (storyFilter != null) {
        storyData['storyFilter'] = storyFilter;
      }

      // الهاشتاقات من نص القصة أو المنشور المشترك
      final storyHashtags = <String>{
        ...extractHashtags(storyText ?? ''),
        ...extractHashtags(postContent ?? ''),
      }.toList();
      if (storyHashtags.isNotEmpty) {
        storyData['hashtags'] = storyHashtags;
      }

      // التحقق من وجود محتوى على الأقل
      if (imageUrl == null && videoUrl == null && storyText == null) {
        throw Exception('Story must have at least image, video, or text');
      }

      final docRef = await _db.collection('stories').add(storyData);
      debugPrint('✅ Story added successfully with ID: ${docRef.id}');

      // إشعار نشر القصة وإشعارات المنشن/الهاشتاق ستُرسَل من Cloud Functions
    } catch (e) {
      debugPrint('❌ Error adding story: $e');
      rethrow;
    }
  }

  Future<void> markStoryViewed(String storyId, String userId) =>
      _db.collection('stories').doc(storyId).update({
        'viewers': FieldValue.arrayUnion([userId])
      });

  Future<void> toggleStoryLike(String storyId, String userId) async {
    final ref = _db.collection('stories').doc(storyId);
    final doc = await ref.get();
    List likes = List.from(doc.data()?['likes'] ?? []);
    likes.contains(userId)
        ? await ref.update({
            'likes': FieldValue.arrayRemove([userId])
          })
        : await ref.update({
            'likes': FieldValue.arrayUnion([userId])
          });
  }

  Future<void> toggleStoryArchive(String storyId, String userId) async {
    final ref = _db.collection('stories').doc(storyId);
    final doc = await ref.get();
    List archivedBy = List.from(doc.data()?['archivedBy'] ?? []);
    archivedBy.contains(userId)
        ? await ref.update({
            'archivedBy': FieldValue.arrayRemove([userId])
          })
        : await ref.update({
            'archivedBy': FieldValue.arrayUnion([userId])
          });
  }

  Stream<List<StoryModel>> streamArchivedStories(String userId) {
    return _db
        .collection('stories')
        .where('archivedBy', arrayContains: userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((doc) {
              final data = doc.data();
              final story = StoryModel.fromMap(data, doc.id);
              return story.copyWith(
                  viewers: _visibleViewers(story.viewers, story.userId));
            }).toList());
  }

  Future<void> addStoryReply(String storyId, String userId, String name,
      String pic, String text) async {
    await _db.collection('stories').doc(storyId).collection('replies').add({
      'userId': userId,
      'userName': name,
      'userPic': pic,
      'text': text,
      'hashtags': extractHashtags(text),
      'createdAt': FieldValue.serverTimestamp()
    });

    // إشعارات المنشن/الهاشتاق ستُرسَل من Cloud Functions
  }

  Future<void> deleteStory(String storyId) async {
    try {
      final doc = await _db.collection('stories').doc(storyId).get();
      if (!doc.exists) return;

      final data = doc.data() ?? {};

      // حذف ملفات التخزين إن وجدت
      if (data['imageStoragePath'] != null &&
          (data['imageStoragePath'] as String).isNotEmpty) {
        try {
          await FirebaseStorage.instance
              .ref()
              .child(data['imageStoragePath'])
              .delete();
        } catch (e) {
          debugPrint('خطأ في حذف صورة القصة: $e');
        }
      }

      if (data['videoStoragePath'] != null &&
          (data['videoStoragePath'] as String).isNotEmpty) {
        try {
          await FirebaseStorage.instance
              .ref()
              .child(data['videoStoragePath'])
              .delete();
        } catch (e) {
          debugPrint('خطأ في حذف فيديو القصة: $e');
        }
      }

      // حذف القصة والردود عليها
      final repliesSnap = await _db
          .collection('stories')
          .doc(storyId)
          .collection('replies')
          .get();
      for (var doc in repliesSnap.docs) {
        await doc.reference.delete();
      }

      // حذف القصة نفسها
      await _db.collection('stories').doc(storyId).delete();
    } catch (e) {
      debugPrint('خطأ في حذف القصة: $e');
      rethrow;
    }
  }

  Future<void> sendGiftInChat(
      {required String roomId,
      required String senderId,
      required String receiverId,
      required Map<String, dynamic> gift}) async {
    await sendMessage(
        roomId,
        MessageModel(
          id: '',
          senderId: senderId,
          text: 'أرسل هدية 🎁',
          type: MessageType.gift,
          giftName: gift['name'],
          timestamp: DateTime.now(),
        ));
  }

  Future<void> recordProfileVisit(String viewerUid, String targetUid) async {
    if (!_isValidId(targetUid) || !_isValidId(viewerUid)) return;
    if (viewerUid == targetUid) return;
    await _db
        .collection('users')
        .doc(targetUid)
        .collection('visitors')
        .doc(viewerUid)
        .set({'timestamp': FieldValue.serverTimestamp()});
  }

  Future<void> toggleProfileLike(String visitorId, String targetUid) async {
    if (!_isValidId(visitorId) ||
        !_isValidId(targetUid) ||
        visitorId == targetUid) {
      return;
    }
    final targetRef = _db.collection('users').doc(targetUid);
    final selfRef = _db.collection('users').doc(visitorId);

    // قراءة وثائق المستخدمين الآخرين مقيّدة بالقواعد — نقرأ حالة الإعجاب
    // من حقل likedProfiles في وثيقة الزائر نفسه ثم نعدّل مصفوفة الهدف فقط
    final selfDoc = await selfRef.get();
    final liked = List<String>.from(selfDoc.data()?['likedProfiles'] ?? []);

    if (liked.contains(targetUid)) {
      await targetRef.update({
        'profileLikes': FieldValue.arrayRemove([visitorId])
      });
      await selfRef.update({
        'likedProfiles': FieldValue.arrayRemove([targetUid])
      });
    } else {
      await targetRef.update({
        'profileLikes': FieldValue.arrayUnion([visitorId])
      });
      await selfRef.update({
        'likedProfiles': FieldValue.arrayUnion([targetUid])
      });
      // مكافأة الإعجاب بالبروفايل
      await _rewardSocialAction(
          userId: visitorId, actionType: 'like', targetId: targetUid);
    }
  }

  Stream<List<UserModel>> streamVisitors(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('visitors')
        .snapshots()
        .asyncMap((snap) async {
      List<UserModel> users = [];
      final visitorIds = <String>[];
      final now = DateTime.now();
      final twentyFourHoursAgo = now.subtract(const Duration(hours: 24));

      for (var d in snap.docs) {
        if (d.id == uid) continue; // تجاهل الزيارات الذاتية القديمة
        final data = d.data();
        final timestamp = data['timestamp'] as Timestamp?;

        if (timestamp != null) {
          final visitTime = timestamp.toDate();
          // فلترة الزوار الذين زاروا خلال آخر 24 ساعة فقط
          if (visitTime.isAfter(twentyFourHoursAgo)) {
            visitorIds.add(d.id);
          }
        }
      }
      if (visitorIds.isEmpty) return users;
      // الملفات العامة عبر Cloud Function — قراءة docs/users للآخرين مقيّدة
      final profiles = await getPublicUserProfiles(visitorIds);
      for (final id in visitorIds) {
        final u = profiles[id];
        if (u != null) users.add(u);
      }
      return users;
    });
  }

  Stream<List<UserModel>> streamFriends(String uid) {
    return _db.collection('users').doc(uid).snapshots().asyncMap((snap) async {
      if (!snap.exists) return <UserModel>[];
      final data = UserModel.fromMap(snap.data() ?? {}, snap.id);
      final friendUids = data.friends;
      if (friendUids.isEmpty) return <UserModel>[];

      // الملفات العامة عبر Cloud Function — قراءة docs/users للآخرين مقيّدة
      final profiles = await getPublicUserProfiles(friendUids);
      return friendUids
          .map((id) => profiles[id])
          .whereType<UserModel>()
          .toList();
    });
  }

  Stream<List<UserModel>> streamUsersFromList(List<String> uids) {
    final unique =
        uids.map((u) => u.trim()).where((u) => u.isNotEmpty).toSet().toList();
    if (unique.isEmpty) return Stream.value([]);
    return Stream.fromFuture(getPublicUserProfiles(unique))
        .map((profiles) => profiles.values.toList());
  }

  Future<Map<String, dynamic>> getDailyRewardStatus(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    return {
      'lastClaimed': doc.data()?['lastClaimedAt'],
      'streak': doc.data()?['rewardStreak'] ?? 0
    };
  }

  Future<String> ensureChatRoomExists(String uidA, String uidB) async {
    final roomId = [uidA, uidB]..sort();
    final id = roomId.join('_');
    final ref = _db.collection('chatRooms').doc(id);
    await ref.set({
      'participants': roomId,
      'lastMessage': '',
      'lastMessageTime': FieldValue.serverTimestamp(),
      'unreadCounts': {uidA: 0, uidB: 0},
      'isGroup': false,
    }, SetOptions(merge: true));
    return id;
  }

  Future<void> toggleFollowRoom(String userId, String roomId) async {
    if (!_isValidId(userId) || !_isValidId(roomId)) return;
    final userRef = _db.collection('users').doc(userId);
    final userDoc = await userRef.get();

    if (!userDoc.exists) return;

    final followingRooms = Map<String, dynamic>.from(
        (userDoc.data()?['following_rooms'] as Map?) ?? {});

    if (followingRooms[roomId] == true) {
      followingRooms.remove(roomId);
    } else {
      followingRooms[roomId] = true;
    }

    await userRef.update({'following_rooms': followingRooms});
  }

  /// قوائم المشاهدين خاصة بالمالك فقط — لغيره نُبقي معرّفه فقط إن وُجد
  /// (للحفاظ على حالة "شوهدت" في واجهة القصص)
  List<String> _visibleViewers(List<String> viewers, String ownerId) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || ownerId == uid) return viewers;
    return viewers.contains(uid) ? [uid] : const [];
  }

  // --- الريلز المنفصلة عن اليوميات ---
  Stream<List<ReelModel>> streamReels({String? authorId}) {
    Query<Map<String, dynamic>> query = _db.collection('reels');
    if (authorId != null && authorId.isNotEmpty) {
      query = query.where('authorId', isEqualTo: authorId);
    } else {
      // العرض العام: أحدث الريلز فقط — بدون حد كان يُسحب كامل كولكشن الريلز
      query = query.orderBy('createdAt', descending: true).limit(80);
    }

    return query.snapshots().handleError((error) {
      debugPrint('Error streaming reels: $error');
    }).map((snapshot) {
      final reels = snapshot.docs
          .map((doc) {
            final reel = ReelModel.fromMap(doc.data(), doc.id);
            return reel.copyWith(
                viewers: _visibleViewers(reel.viewers, reel.authorId));
          })
          .where((reel) => reel.privacy == PrivacyLevel.public)
          .toList();
      reels.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return reels;
    });
  }

  Stream<List<ReelModel>> streamUserReels(String userId) {
    if (userId.isEmpty) return Stream.value(const <ReelModel>[]);
    return _db
        .collection('reels')
        .where('authorId', isEqualTo: userId)
        .orderBy('createdAt', descending: true)
        .limit(60)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
              final reel = ReelModel.fromMap(doc.data(), doc.id);
              return reel.copyWith(
                  viewers: _visibleViewers(reel.viewers, reel.authorId));
            }).toList());
  }

  Future<String> addReel(ReelModel reel) async {
    final map = reel.toMap();
    map['hashtags'] = extractHashtags(reel.caption);
    final ref = await _db.collection('reels').add(map);

    // إشعارات المنشن/الهاشتاق ستُرسَل من Cloud Functions
    return ref.id;
  }

  Future<ReelModel?> getReelById(String reelId) async {
    if (reelId.isEmpty) return null;
    final doc = await _db.collection('reels').doc(reelId).get();
    if (!doc.exists) return null;
    final reel = ReelModel.fromMap(doc.data()!, doc.id);
    return reel.copyWith(
        viewers: _visibleViewers(reel.viewers, reel.authorId));
  }

  Future<void> toggleReelLike(String reelId, String userId) async {
    if (reelId.isEmpty || userId.isEmpty) return;
    final ref = _db.collection('reels').doc(reelId);

    // الإشعار يُرسَل من Cloud Function (sendReelLikeNotification)
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;
      final likes = List<String>.from(snapshot.data()?['likes'] ?? const []);
      transaction.update(ref, {
        'likes': likes.contains(userId)
            ? FieldValue.arrayRemove([userId])
            : FieldValue.arrayUnion([userId]),
      });
    });
  }

  Future<void> toggleReelSave(String reelId, String userId) async {
    if (reelId.isEmpty || userId.isEmpty) return;
    final ref = _db.collection('reels').doc(reelId);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;
      final savedBy =
          List<String>.from(snapshot.data()?['savedBy'] ?? const []);
      transaction.update(ref, {
        'savedBy': savedBy.contains(userId)
            ? FieldValue.arrayRemove([userId])
            : FieldValue.arrayUnion([userId]),
      });
    });
  }

  Future<void> incrementReelView(String reelId, String userId) async {
    if (reelId.isEmpty || userId.isEmpty) return;
    final ref = _db.collection('reels').doc(reelId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final viewers = List<String>.from(snap.data()?['viewers'] ?? const []);
      if (viewers.contains(userId)) return; // مشاهد سابق — لا نكرر العدّ
      tx.update(ref, {
        'viewers': FieldValue.arrayUnion([userId]),
        'viewCount': FieldValue.increment(1),
      });
    });
  }

  Stream<List<Map<String, dynamic>>> streamReelComments(String reelId) {
    return _db
        .collection('reels')
        .doc(reelId)
        .collection('comments')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => {...doc.data(), 'id': doc.id}).toList());
  }

  Future<void> addReelComment(
      String reelId, String userId, String name, String pic, String text,
      {String? parentId, String? replyToName}) async {
    if (reelId.isEmpty || userId.isEmpty || text.trim().isEmpty) return;

    // الإشعار يُرسَل من Cloud Function (sendReelCommentNotification)
    await _db
        .collection('reels')
        .doc(reelId)
        .collection('comments')
        .add({
      'userId': userId,
      'userName': name,
      'userPic': pic,
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'parentId': parentId,
      'replyToName': replyToName,
      'likes': <String>[],
      'hashtags': extractHashtags(text),
    });
    await _db.collection('reels').doc(reelId).update({
      'commentCount': FieldValue.increment(1),
    });

    // إشعارات المنشن/الهاشتاق ستُرسَل من Cloud Functions
  }

  Future<void> toggleReelCommentLike(
      String reelId, String commentId, String userId) async {
    if (reelId.isEmpty || commentId.isEmpty || userId.isEmpty) return;
    final ref = _db
        .collection('reels')
        .doc(reelId)
        .collection('comments')
        .doc(commentId);
    final doc = await ref.get();
    List likes = List.from(doc.data()?['likes'] ?? []);

    likes.contains(userId)
        ? await ref.update({
            'likes': FieldValue.arrayRemove([userId])
          })
        : await ref.update({
            'likes': FieldValue.arrayUnion([userId])
          });
  }

  Future<void> deleteReelComment(String reelId, String commentId) async {
    if (reelId.isEmpty || commentId.isEmpty) return;
    await _db
        .collection('reels')
        .doc(reelId)
        .collection('comments')
        .doc(commentId)
        .delete();
    await _db.collection('reels').doc(reelId).update({
      'commentCount': FieldValue.increment(-1),
    });
  }

  Future<void> incrementReelShare(String reelId) async {
    if (reelId.isEmpty) return;
    await _db.collection('reels').doc(reelId).update({
      'shareCount': FieldValue.increment(1),
    });
  }

  Future<void> deleteReel(String reelId, String? storagePath) async {
    if (reelId.isEmpty) return;

    // حذف من Firestore
    await _db.collection('reels').doc(reelId).delete();

    // حذف الفيديو من Storage إذا كان هناك مسار
    if (storagePath != null && storagePath.isNotEmpty) {
      try {
        await StorageService.deleteReelVideo(storagePath);
      } catch (e) {
        debugPrint('Error deleting video from storage: $e');
      }
    }
  }
}
