import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/user_model.dart';
import 'firestore_service.dart';

/// خدمة إدارة الأصدقاء باستخدام مجموعة friendRequests
/// Friends service using friendRequests collection
class FriendsService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // الحصول على المستخدم الحالي
  User? get currentUser => _auth.currentUser;

  // التحقق من تسجيل الدخول
  bool get isAuthenticated => currentUser != null;

  // الحصول على معرف المستخدم
  String? get userId => currentUser?.uid;

  /// إرسال طلب صداقة
  /// Send friend request
  Future<void> sendFriendRequest(String receiverId) async {
    if (!isAuthenticated) {
      throw Exception('User must be authenticated to send friend request');
    }

    try {
      // التحقق من عدم وجود طلب سابق
      final existingRequest = await _firestore
          .collection('friendRequests')
          .where('senderId', isEqualTo: userId)
          .where('receiverId', isEqualTo: receiverId)
          .get();

      if (existingRequest.docs.isNotEmpty) {
        throw Exception('Friend request already sent');
      }

      // إنشاء طلب صداقة جديد
      await _firestore.collection('friendRequests').add({
        'senderId': userId,
        'receiverId': receiverId,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error sending friend request: $e');
      throw Exception('Failed to send friend request: $e');
    }
  }

  /// قبول طلب صداقة
  /// Accept friend request
  Future<void> acceptFriendRequest(String requestId) async {
    try {
      final requestRef = _firestore.collection('friendRequests').doc(requestId);
      final requestDoc = await requestRef.get();
      final data = requestDoc.data();
      if (!requestDoc.exists || data == null) {
        throw Exception('Friend request not found');
      }
      if (data['status'] != 'pending') {
        throw Exception('Friend request is not pending');
      }
      final senderId = data['senderId'] as String?;
      final receiverId = data['receiverId'] as String?;

      final batch = _firestore.batch();
      batch.update(requestRef, {
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
      });
      // مزامنة مصفوفة friends في وثائق المستخدمين (تُستخدم في الإحصائيات والشركاء)
      if (senderId != null && receiverId != null) {
        batch.update(_firestore.collection('users').doc(senderId), {
          'friends': FieldValue.arrayUnion([receiverId])
        });
        batch.update(_firestore.collection('users').doc(receiverId), {
          'friends': FieldValue.arrayUnion([senderId])
        });
      }
      await batch.commit();
    } catch (e) {
      debugPrint('Error accepting friend request: $e');
      throw Exception('Failed to accept friend request: $e');
    }
  }

  /// رفض طلب صداقة
  /// Reject friend request
  Future<void> rejectFriendRequest(String requestId) async {
    try {
      await _firestore.collection('friendRequests').doc(requestId).update({
        'status': 'rejected',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error rejecting friend request: $e');
      throw Exception('Failed to reject friend request: $e');
    }
  }

  /// إلغاء طلب صداقة
  /// Cancel friend request
  Future<void> cancelFriendRequest(String requestId) async {
    try {
      await _firestore.collection('friendRequests').doc(requestId).delete();
    } catch (e) {
      debugPrint('Error canceling friend request: $e');
      throw Exception('Failed to cancel friend request: $e');
    }
  }

  /// إزالة صديق
  /// Remove friend
  Future<void> removeFriend(String friendId) async {
    if (!isAuthenticated) return;

    try {
      // البحث عن طلب الصداقة المقبول وحذفه
      final requests = await _firestore
          .collection('friendRequests')
          .where('status', isEqualTo: 'accepted')
          .where(Filter.or(
            Filter.and(
              Filter('senderId', isEqualTo: userId),
              Filter('receiverId', isEqualTo: friendId),
            ),
            Filter.and(
              Filter('senderId', isEqualTo: friendId),
              Filter('receiverId', isEqualTo: userId),
            ),
          ))
          .get();

      final batch = _firestore.batch();
      for (var doc in requests.docs) {
        final data = doc.data();
        final senderId = data['senderId'] as String?;
        final receiverId = data['receiverId'] as String?;
        if (userId != null && senderId != null && receiverId != null) {
          batch.update(_firestore.collection('users').doc(userId!), {
            'friends': FieldValue.arrayRemove([friendId])
          });
          batch.update(_firestore.collection('users').doc(friendId), {
            'friends': FieldValue.arrayRemove([userId])
          });
        }
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      debugPrint('Error removing friend: $e');
      throw Exception('Failed to remove friend: $e');
    }
  }

  /// الحصول على قائمة الأصدقاء (status = accepted)
  /// Get friends list (status = accepted)
  Stream<List<Map<String, dynamic>>> getFriendsStream() {
    if (!isAuthenticated) return Stream.value([]);

    return _firestore
        .collection('friendRequests')
        .where(Filter.or(
          Filter('senderId', isEqualTo: userId),
          Filter('receiverId', isEqualTo: userId),
        ))
        .where('status', isEqualTo: 'accepted')
        .snapshots()
        .asyncMap((snapshot) async {
      final friendIds = <String>[];
      final requestByFriend = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      final dataByFriend = <String, Map<String, dynamic>>{};

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final senderId = data['senderId'] as String;
        final receiverId = data['receiverId'] as String;
        final friendId = senderId == userId ? receiverId : senderId;
        friendIds.add(friendId);
        requestByFriend[friendId] = doc;
        dataByFriend[friendId] = data;
      }

      // جلب البيانات العامة دفعة واحدة عبر Cloud Function
      // (قراءة docs/users للآخرين مقيّدة بالمالك/الأدمن)
      final profiles = await FirestoreService()
          .getPublicUserProfiles(friendIds.toSet().toList());

      final friends = <Map<String, dynamic>>[];
      for (final friendId in friendIds.toSet()) {
        final user = profiles[friendId];
        if (user == null) continue;
        final data = dataByFriend[friendId] ?? {};
        friends.add({
          'id': friendId,
          'name': user.name.isNotEmpty ? user.name : 'Unknown',
          'email': '',
          'photo': user.profilePic,
          'fcmToken': '',
          'requestId': requestByFriend[friendId]?.id ?? '',
          'timestamp': data['timestamp'],
          'royalId': user.royalId,
        });
      }
      
      // ترتيب حسب الوقت
      friends.sort((a, b) {
        final aTime = a['timestamp'] as Timestamp?;
        final bTime = b['timestamp'] as Timestamp?;
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });
      
      return friends;
    });
  }

  /// الحصول على طلبات الصداقة المستلمة (pending)
  /// Get received friend requests (pending)
  Stream<List<Map<String, dynamic>>> getReceivedRequestsStream() {
    if (!isAuthenticated) return Stream.value([]);

    return _firestore
        .collection('friendRequests')
        .where('receiverId', isEqualTo: userId)
        .where('status', isEqualTo: 'pending')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .asyncMap((snapshot) async {
      final senderIds = snapshot.docs
          .map((doc) => doc.data()['senderId'] as String? ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      final profiles = await FirestoreService()
          .getPublicUserProfiles(senderIds);

      final requests = <Map<String, dynamic>>[];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final senderId = data['senderId'] as String;
        final user = profiles[senderId];
        if (user == null) continue;
        requests.add({
          'id': doc.id,
          'senderId': senderId,
          'name': user.name.isNotEmpty ? user.name : 'Unknown',
          'email': '',
          'photo': user.profilePic,
          'royalId': user.royalId,
          'timestamp': data['timestamp'],
        });
      }

      return requests;
    });
  }

  /// الحصول على طلبات الصداقة المرسلة (pending)
  /// Get sent friend requests (pending)
  Stream<List<Map<String, dynamic>>> getSentRequestsStream() {
    if (!isAuthenticated) return Stream.value([]);

    return _firestore
        .collection('friendRequests')
        .where('senderId', isEqualTo: userId)
        .where('status', isEqualTo: 'pending')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .asyncMap((snapshot) async {
      final receiverIds = snapshot.docs
          .map((doc) => doc.data()['receiverId'] as String? ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      final profiles = await FirestoreService()
          .getPublicUserProfiles(receiverIds);

      final requests = <Map<String, dynamic>>[];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final receiverId = data['receiverId'] as String;
        final user = profiles[receiverId];
        if (user == null) continue;
        requests.add({
          'id': doc.id,
          'receiverId': receiverId,
          'name': user.name.isNotEmpty ? user.name : 'Unknown',
          'email': '',
          'photo': user.profilePic,
          'royalId': user.royalId,
          'timestamp': data['timestamp'],
        });
      }

      return requests;
    });
  }

  /// التحقق من حالة الصداقة بين مستخدمين
  /// Check friendship status between users
  Future<String> getFriendshipStatus(String otherUserId) async {
    if (!isAuthenticated) return 'none';

    try {
      final request = await _firestore
          .collection('friendRequests')
          .where(Filter.or(
            Filter.and(
              Filter('senderId', isEqualTo: userId),
              Filter('receiverId', isEqualTo: otherUserId),
            ),
            Filter.and(
              Filter('senderId', isEqualTo: otherUserId),
              Filter('receiverId', isEqualTo: userId),
            ),
          ))
          .limit(1)
          .get();

      if (request.docs.isEmpty) return 'none';
      
      final status = request.docs.first.data()['status'] as String?;
      return status ?? 'none';
    } catch (e) {
      debugPrint('Error checking friendship status: $e');
      return 'none';
    }
  }

  /// البحث عن مستخدمين (لإضافة أصدقاء)
  /// Search users (for adding friends)
  Future<List<Map<String, dynamic>>> searchUsers(String query) async {
    if (!isAuthenticated) return [];

    try {
      // البحث بالاسم أو البريد الإلكتروني
      final snapshot = await _firestore
          .collection('users')
          .where(Filter.or(
            Filter('name', isGreaterThanOrEqualTo: query),
            Filter('email', isGreaterThanOrEqualTo: query),
          ))
          .where(FieldPath.documentId, isNotEqualTo: userId)
          .limit(20)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'name': data['name'] ?? data['displayName'] ?? 'Unknown',
          'email': data['email'] ?? '',
          'photo': data['photo'] ?? data['profilePic'] ?? data['avatar'] ?? '',
        };
      }).toList();
    } catch (e) {
      debugPrint('Error searching users: $e');
      return [];
    }
  }

  /// الحصول على عدد الأصدقاء
  /// Get friends count
  Stream<int> getFriendsCountStream() {
    if (!isAuthenticated) return Stream.value(0);

    return _firestore
        .collection('friendRequests')
        .where(Filter.or(
          Filter('senderId', isEqualTo: userId),
          Filter('receiverId', isEqualTo: userId),
        ))
        .where('status', isEqualTo: 'accepted')
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }
}
