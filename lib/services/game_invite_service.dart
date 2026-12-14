import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'unity_bridge.dart';
import 'unity_game_service.dart';

/// خدمة إدارة دعوات اللعب
/// Game invite service for managing game invitations
class GameInviteService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  // static final UnityBridge _unityBridge = UnityBridge.instance; // Temporarily disabled

  // الحصول على المستخدم الحالي
  User? get currentUser => _auth.currentUser;

  // التحقق من تسجيل الدخول
  bool get isAuthenticated => currentUser != null;

  // الحصول على معرف المستخدم
  String? get userId => currentUser?.uid;

  Future<String> createUnityGameInvite({
    required String receiverId,
    required String roomId,
    required String gameId,
    required String gameName,
    int entryPoints = 100,
    int winReward = 200,
  }) async {
    final user = currentUser;
    if (user == null) throw Exception('يجب تسجيل الدخول لإرسال الدعوة');
    if (receiverId.isEmpty || roomId.isEmpty || receiverId == user.uid) {
      throw Exception('بيانات الدعوة غير صالحة');
    }

    final senderDoc = await _firestore.collection('users').doc(user.uid).get();
    final sender = senderDoc.data() ?? <String, dynamic>{};
    final friendIds = (sender['friends'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toSet();
    if (!friendIds.contains(receiverId)) {
      throw Exception('يمكنك دعوة أصدقائك فقط');
    }

    final invite = await _firestore.collection('gameInvites').add({
      'senderId': user.uid,
      'senderName': sender['name'] ??
          sender['displayName'] ??
          user.displayName ??
          'اللاعب',
      'senderPhoto':
          sender['profilePic'] ?? sender['avatarUrl'] ?? user.photoURL ?? '',
      'receiverId': receiverId,
      'roomName': roomId,
      'playerCount': 2,
      'entryPoints': entryPoints,
      'gameType': gameId,
      'gameName': gameName,
      'winReward': winReward,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt':
          Timestamp.fromDate(DateTime.now().add(const Duration(minutes: 10))),
    });
    return invite.id;
  }

  /// إنشاء دعوة لعب
  /// Create game invite
  Future<String?> createGameInvite({
    required String receiverId,
    String? gameType,
  }) async {
    if (!isAuthenticated) {
      throw Exception('User must be authenticated to create game invite');
    }

    try {
      // 1. فتح Unity وإنشاء غرفة Photon
      final roomData = await _createPhotonRoom();

      if (roomData == null) {
        throw Exception('Failed to create Photon room');
      }

      // 2. جلب بيانات المرسل
      final senderData = await _getSenderData();

      // 3. إنشاء وثيقة الدعوة في Firestore
      final inviteRef = await _firestore.collection('gameInvites').add({
        'senderId': userId,
        'senderName': senderData['name'],
        'senderPhoto': senderData['photo'],
        'receiverId': receiverId,
        'roomName': roomData['roomName'],
        'playerCount': roomData['playerCount'],
        'entryPoints': roomData['entryPoints'],
        'status': 'pending',
        'gameType': gameType ?? 'unknown',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(minutes: 10)),
        ),
      });

      return inviteRef.id;
    } catch (e) {
      debugPrint('Error creating game invite: $e');
      throw Exception('Failed to create game invite: $e');
    }
  }

  /// إنشاء غرفة Photon عبر Unity
  /// Create Photon room via Unity
  Future<Map<String, dynamic>?> _createPhotonRoom() async {
    try {
      // Temporarily disabled - Unity integration not available
      // Return mock data for now
      final roomName = 'room_${DateTime.now().millisecondsSinceEpoch}';
      debugPrint(
          'Unity integration disabled - using mock room data: $roomName');

      return {
        'roomName': roomName,
        'playerCount': 2,
        'entryPoints': 250,
      };
    } catch (e) {
      debugPrint('Error creating Photon room: $e');
      throw Exception('فشل إنشاء غرفة Photon: $e');
    }
  }

  /// جلب بيانات المرسل
  /// Get sender data
  Future<Map<String, dynamic>> _getSenderData() async {
    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return {
          'name': data['name'] ??
              data['displayName'] ??
              currentUser?.displayName ??
              'Unknown',
          'photo': data['photo'] ??
              data['profilePic'] ??
              data['avatar'] ??
              currentUser?.photoURL ??
              '',
        };
      }
    } catch (e) {
      debugPrint('Error fetching sender data: $e');
    }

    // البيانات الافتراضية
    return {
      'name': currentUser?.displayName ?? 'Unknown',
      'photo': currentUser?.photoURL ?? '',
    };
  }

  /// قبول دعوة اللعب
  /// Accept game invite
  Future<void> acceptGameInvite(String inviteId) async {
    // 1. التحقق من الاتصال بالإنترنت
    final connectivity = await Connectivity().checkConnectivity();
    if (connectivity.isEmpty ||
        connectivity.every((result) => result == ConnectivityResult.none)) {
      throw Exception(
          'لا يوجد اتصال بالإنترنت. يرجى التحقق من اتصالك والمحاولة مرة أخرى.');
    }

    try {
      // 2. استخدام Transaction لمنع القبول المتكرر
      Map<String, dynamic>? inviteData;

      await _firestore.runTransaction((transaction) async {
        final inviteRef = _firestore.collection('gameInvites').doc(inviteId);
        final snapshot = await transaction.get(inviteRef);

        if (!snapshot.exists) {
          throw Exception('الدعوة غير موجودة');
        }

        final data = snapshot.data() as Map<String, dynamic>;
        final status = data['status'] as String?;
        final receiverId = data['receiverId'] as String?;
        final expiresAt = data['expiresAt'] as Timestamp?;

        // التحقق من المستقبل
        if (receiverId != userId) {
          throw Exception('الدعوة غير موجهة إليك');
        }

        // التحقق من الحالة
        if (status != 'pending') {
          if (status == 'joined') {
            throw Exception('تم الانضمام لهذه الدعوة بالفعل');
          } else if (status == 'joining') {
            throw Exception('جاري محاولة الانضمام للغرفة حالياً');
          } else if (status == 'rejected') {
            throw Exception('تم رفض هذه الدعوة بالفعل');
          } else if (status == 'expired') {
            throw Exception('هذه الدعوة منتهية الصلاحية');
          } else if (status == 'failed') {
            throw Exception(
                'فشلت محاولة الانضمام لهذه الدعوة. يمكنك المحاولة مرة أخرى.');
          } else {
            throw Exception('حالة الدعوة غير صالحة: $status');
          }
        }

        // التحقق من الصلاحية
        if (expiresAt != null && expiresAt.toDate().isBefore(DateTime.now())) {
          throw Exception('هذه الدعوة منتهية الصلاحية');
        }

        // تحديث الحالة إلى joining (وليس accepted بعد)
        transaction.update(inviteRef, {
          'status': 'joining',
          'respondedAt': FieldValue.serverTimestamp(),
        });

        // حفظ البيانات للاستخدام بعد Transaction
        inviteData = data;
      });

      // 3. بعد نجاح Transaction، استخرج البيانات
      if (inviteData == null) {
        throw Exception('فشل استخراج بيانات الدعوة');
      }

      final roomName = inviteData!['roomName'] as String?;
      final playerCount = inviteData!['playerCount'] as int?;
      final entryPoints = inviteData!['entryPoints'] as int?;
      final gameType = inviteData!['gameType'] as String?;

      if (roomName == null) {
        throw Exception('اسم الغرفة مفقود');
      }

      // 4. الانضمام إلى غرفة Photon مع timeout (يُستدعى مرة واحدة فقط)
      await _joinPhotonRoomWithTimeout(
        inviteId: inviteId,
        roomName: roomName,
        playerCount: playerCount ?? 2,
        entryPoints: entryPoints ?? 250,
        winReward: (inviteData!['winReward'] as num?)?.toInt() ?? 200,
        gameName: inviteData!['gameName'] as String? ?? '',
        gameType: gameType ?? '',
      );
    } catch (e) {
      debugPrint('Error accepting game invite: $e');

      // 6. معالجة فشل Photon - إعادة الحالة إلى pending أو failed
      try {
        await _firestore.collection('gameInvites').doc(inviteId).update({
          'status': 'failed',
          'failedAt': FieldValue.serverTimestamp(),
          'errorMessage': e.toString(),
        });
      } catch (updateError) {
        debugPrint('Error updating invite status to pending: $updateError');
      }

      throw Exception('فشل قبول الدعوة: $e');
    }
  }

  /// الانضمام إلى غرفة Photon مع timeout
  /// Join Photon room with timeout
  Future<void> _joinPhotonRoomWithTimeout({
    required String inviteId,
    required String roomName,
    required int playerCount,
    required int entryPoints,
    required int winReward,
    required String gameName,
    required String gameType,
  }) async {
    var entryCharged = false;
    var chargeMatchId = inviteId;
    try {
      if (!UnityGameRegistry.isUnityGame(gameType)) {
        throw Exception('هذه الدعوة ليست لإحدى ألعاب Unity');
      }
      final config = UnityGameRegistry.getGame(gameType);
      final isServerManagedSnake = gameType == 'royal_snake';
      final user = currentUser;
      if (user == null) throw Exception('انتهت جلسة تسجيل الدخول');
      final profileDoc =
          await _firestore.collection('users').doc(user.uid).get();
      final profile = profileDoc.data() ?? <String, dynamic>{};
      final name = (profile['name'] ??
              profile['displayName'] ??
              user.displayName ??
              'اللاعب')
          .toString();
      final photo = (profile['profilePic'] ??
              profile['avatarUrl'] ??
              profile['photoUrl'] ??
              user.photoURL ??
              '')
          .toString();
      var points = (profile['points'] as num?)?.toInt() ?? 0;
      if (!isServerManagedSnake) {
        final charged = await UnityGameService.instance.deductEntryPoints(
          gameId: gameType,
          entryCost: entryPoints,
        );
        if (!charged) throw Exception('رصيد النقاط لا يكفي للدخول');
        entryCharged = true;
        chargeMatchId =
            'invite_${inviteId}_${DateTime.now().microsecondsSinceEpoch}';
        points -= entryPoints;
        UnityBridge.instance.pointsBalance.value = points;
      }
      final userData = {
        'userId': user.uid,
        'name': name,
        'profilePic': photo,
        'points': points,
        'entryCost': entryPoints,
        'winReward': winReward,
        'gameId': gameType,
        'gameName': gameName.isNotEmpty ? gameName : config.gameName,
      };

      await UnityBridge.instance.initialize();
      UnityBridge.instance.cacheGameData(userData);
      UnityBridge.instance.cacheInviteData({
        'roomId': roomName,
        'inviteId': inviteId,
        'entryPoints': entryPoints,
      });

      final opened = await const MethodChannel('com.royaldoor.unity')
              .invokeMethod<bool>('openUnityGame', {
            'gameName': userData['gameName'],
            'playerName': name,
            'playerPhotoUrl': photo,
            'playerPoints': points,
            'gameId': gameType,
            'entryCost': entryPoints,
            'winReward': winReward,
            'userDataJson': jsonEncode(userData),
          }) ??
          false;
      if (!opened) throw Exception('تعذر فتح لعبة Unity');
    } catch (e) {
      if (entryCharged) {
        final balance = await UnityGameService.instance.refundEntryPoints(
          gameId: gameType,
          matchId: chargeMatchId,
          entryCost: entryPoints,
        );
        if (balance != null) UnityBridge.instance.pointsBalance.value = balance;
      }
      debugPrint('Error joining Photon room: $e');
      throw Exception('فشل الانضمام للغرفة: $e');
    }
  }

  /// رفض دعوة اللعب
  /// Reject game invite
  Future<void> rejectGameInvite(String inviteId) async {
    try {
      await _firestore.collection('gameInvites').doc(inviteId).update({
        'status': 'rejected',
        'respondedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error rejecting game invite: $e');
      throw Exception('Failed to reject game invite: $e');
    }
  }

  /// إلغاء دعوة اللعب
  /// Cancel game invite
  Future<void> cancelGameInvite(String inviteId) async {
    try {
      await _firestore.collection('gameInvites').doc(inviteId).update({
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error cancelling game invite: $e');
      throw Exception('Failed to cancel game invite: $e');
    }
  }

  /// الحصول على الدعوات المستلمة
  /// Get received game invites
  Stream<List<Map<String, dynamic>>> getReceivedInvitesStream() {
    if (!isAuthenticated) return Stream.value([]);

    return _firestore
        .collection('gameInvites')
        .where('receiverId', isEqualTo: userId)
        .where('status', isEqualTo: 'pending')
        .where('expiresAt', isGreaterThan: Timestamp.now())
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'senderId': data['senderId'],
          'senderName': data['senderName'],
          'senderPhoto': data['senderPhoto'],
          'roomName': data['roomName'],
          'playerCount': data['playerCount'],
          'entryPoints': data['entryPoints'],
          'gameType': data['gameType'],
          'status': data['status'],
          'createdAt': data['createdAt'],
          'expiresAt': data['expiresAt'],
        };
      }).toList();
    });
  }

  /// الحصول على الدعوات المرسلة
  /// Get sent game invites
  Stream<List<Map<String, dynamic>>> getSentInvitesStream() {
    if (!isAuthenticated) return Stream.value([]);

    return _firestore
        .collection('gameInvites')
        .where('senderId', isEqualTo: userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'receiverId': data['receiverId'],
          'roomName': data['roomName'],
          'playerCount': data['playerCount'],
          'entryPoints': data['entryPoints'],
          'gameType': data['gameType'],
          'status': data['status'],
          'createdAt': data['createdAt'],
          'expiresAt': data['expiresAt'],
          'respondedAt': data['respondedAt'],
          'cancelledAt': data['cancelledAt'],
        };
      }).toList();
    });
  }

  /// تنظيف الدعوات المنتهية الصلاحية
  /// Clean up expired invites
  Future<void> cleanupExpiredInvites() async {
    try {
      final now = Timestamp.now();
      final snapshot = await _firestore
          .collection('gameInvites')
          .where('expiresAt', isLessThan: now)
          .where('status', isEqualTo: 'pending')
          .get();

      for (var doc in snapshot.docs) {
        await doc.reference.update({
          'status': 'expired',
          'expiredAt': FieldValue.serverTimestamp(),
        });
      }

      debugPrint('Cleaned up ${snapshot.docs.length} expired invites');
    } catch (e) {
      debugPrint('Error cleaning up expired invites: $e');
    }
  }

  /// التحقق من صلاحية الدعوة
  /// Check if invite is still valid
  Future<bool> isInviteValid(String inviteId) async {
    try {
      final doc =
          await _firestore.collection('gameInvites').doc(inviteId).get();
      if (!doc.exists) return false;

      final data = doc.data() as Map<String, dynamic>;
      final status = data['status'] as String?;
      final expiresAt = data['expiresAt'] as Timestamp?;

      if (status != 'pending') return false;
      if (expiresAt == null) return false;

      return expiresAt.toDate().isAfter(DateTime.now());
    } catch (e) {
      debugPrint('Error checking invite validity: $e');
      return false;
    }
  }

  /// الحصول على تفاصيل دعوة محددة
  /// Get specific invite details
  Future<Map<String, dynamic>?> getInviteDetails(String inviteId) async {
    try {
      final doc =
          await _firestore.collection('gameInvites').doc(inviteId).get();
      if (!doc.exists) return null;

      final data = doc.data() as Map<String, dynamic>;
      return {
        'id': doc.id,
        'senderId': data['senderId'],
        'senderName': data['senderName'],
        'senderPhoto': data['senderPhoto'],
        'receiverId': data['receiverId'],
        'roomName': data['roomName'],
        'playerCount': data['playerCount'],
        'entryPoints': data['entryPoints'],
        'gameType': data['gameType'],
        'status': data['status'],
        'createdAt': data['createdAt'],
        'expiresAt': data['expiresAt'],
        'respondedAt': data['respondedAt'],
        'cancelledAt': data['cancelledAt'],
        'expiredAt': data['expiredAt'],
      };
    } catch (e) {
      debugPrint('Error getting invite details: $e');
      return null;
    }
  }

  /// فتح Unity مباشرة لبدء اللعب
  /// Open Unity directly to start playing
  Future<void> openUnityGame() async {
    try {
      if (kIsWeb) {
        debugPrint('Web: Unity not available');
        return;
      }

      // سيتم فتح شاشة Unity من خلال التنقل في Flutter
      // هذه الدالة للاستخدام المستقبلي
      debugPrint('Unity game opening requested');
    } catch (e) {
      debugPrint('Error opening Unity: $e');
    }
  }
}
