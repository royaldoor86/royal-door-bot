import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/chat_model.dart';
import '../models/post_model.dart';
import '../models/reel_model.dart';
import '../models/story_model.dart';
import '../models/user_model.dart';
import 'firestore_service.dart';

/// خدمة مركزية لإدارة المستخدمين المحظورين.
/// توفر قائمة الحظر المخزّنة مؤقتاً ودوال فلترة جاهزة
/// لإخفاء محتوى المحظورين في اليوميات والمحادثات والأصدقاء.
class BlockedUsersService extends ChangeNotifier {
  BlockedUsersService._();
  static final BlockedUsersService instance = BlockedUsersService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Set<String> _blockedUids = {};
  bool _loaded = false;

  Set<String> get blockedUids => Set.unmodifiable(_blockedUids);
  bool get isLoaded => _loaded;

  String? get _myUid => _auth.currentUser?.uid;

  /// تحميل قائمة المحظورين (مرة واحدة + إعادة عند الحاجة)
  Future<void> ensureLoaded({bool force = false}) async {
    final uid = _myUid;
    if (uid == null) return;
    if (_loaded && !force) return;
    try {
      final userDoc = await _db.collection('users').doc(uid).get();
      final fromArray = List<String>.from(
          (userDoc.data()?['blockedUsers'] as List?) ?? const []);
      final subSnap = await _db
          .collection('users')
          .doc(uid)
          .collection('blockedUsers')
          .get();
      _blockedUids = {
        ...fromArray,
        ...subSnap.docs.map((d) => d.id),
      }..remove(uid);
      _loaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('BlockedUsersService.ensureLoaded error: $e');
    }
  }

  /// استدعاء بعد حظر/فك حظر لتحديث الكاش فوراً
  Future<void> refresh() => ensureLoaded(force: true);

  bool isBlockedByMe(String uid) => _blockedUids.contains(uid);

  /// هل يوجد حظر في أي اتجاه بيني وبين المستخدم الآخر؟
  /// [otherBlockedUsers] يمكن تمريرها إن كانت متوفرة لتفادي طلب شبكة إضافي.
  Future<bool> isBlockedEitherWay(String otherUid,
      {List<String>? otherBlockedUsers}) async {
    final myUid = _myUid;
    if (myUid == null || otherUid.isEmpty || otherUid == myUid) return false;
    await ensureLoaded();
    if (_blockedUids.contains(otherUid)) return true;
    try {
      final otherBlocked = otherBlockedUsers ??
          (await FirestoreService().getPublicUserProfile(otherUid))
              ?.blockedUsers ??
          const <String>[];
      return otherBlocked.contains(myUid);
    } catch (_) {
      return false;
    }
  }

  // ---------- فلاتر الستايلات (تُستخدم داخل StreamBuilder) ----------

  /// فلترة منشورات/قصص/ريلز حسبها — تُعيد البث بعد تحميل قائمة الحظر
  Stream<List<T>> filteredByAuthor<T>(
      Stream<List<T>> source, String? Function(T item) authorIdOf) async* {
    await ensureLoaded();
    await for (final list in source) {
      yield list.where((item) {
        final author = authorIdOf(item);
        return author == null || author.isEmpty || !_blockedUids.contains(author);
      }).toList();
    }
  }

  Stream<List<PostModel>> filterPosts(Stream<List<PostModel>> source) =>
      filteredByAuthor(source, (p) => p.authorId);

  Stream<List<StoryModel>> filterStories(Stream<List<StoryModel>> source) =>
      filteredByAuthor(source, (s) => s.userId);

  Stream<List<ReelModel>> filterReels(Stream<List<ReelModel>> source) =>
      filteredByAuthor(source, (r) => r.authorId);

  Stream<List<UserModel>> filterUsers(Stream<List<UserModel>> source) =>
      filteredByAuthor(source, (u) => u.uid);

  /// إخفاء المحادثات الخاصة مع المحظورين من قائمة الدردشات
  Stream<List<ChatRoomModel>> filterChatRooms(
      Stream<List<ChatRoomModel>> source, String myUid) async* {
    await ensureLoaded();
    await for (final rooms in source) {
      yield rooms.where((room) {
        if (room.isGroup) return true;
        final others = room.participants.where((id) => id != myUid);
        final other = others.isEmpty ? null : others.first;
        return other == null || !_blockedUids.contains(other);
      }).toList();
    }
  }
}
