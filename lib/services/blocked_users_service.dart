import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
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
  String? _loadedUid;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSubscription;

  Set<String> get blockedUids => Set.unmodifiable(_blockedUids);
  bool get isLoaded => _loaded;

  String? get _myUid => _auth.currentUser?.uid;

  /// تحميل قائمة المحظورين (مرة واحدة + إعادة عند الحاجة)
  Future<void> ensureLoaded({bool force = false}) async {
    final uid = _myUid;
    if (uid == null) {
      await _userSubscription?.cancel();
      _userSubscription = null;
      _blockedUids = {};
      _loaded = false;
      _loadedUid = null;
      return;
    }
    if (_loaded && _loadedUid == uid && !force) return;
    try {
      if (_loadedUid != null && _loadedUid != uid) {
        await _userSubscription?.cancel();
        _userSubscription = null;
        _blockedUids = {};
      }
      final userRef = _db.collection('users').doc(uid);
      final userDoc = await userRef.get();
      final fromArray = List<String>.from(
          (userDoc.data()?['blockedUsers'] as List?) ?? const []);
      final subSnap = await _db
          .collection('users')
          .doc(uid)
          .collection('blockedUsers')
          .get();
      final exclusions = await FirebaseFunctions.instanceFor(
        region: 'us-central1',
      ).httpsCallable('getBlockExclusionUids').call();
      final serverUids = (exclusions.data is Map
              ? (exclusions.data as Map)['uids']
              : null) as List? ?? const [];
      final localSubcollection = subSnap.docs.map((d) => d.id).toSet();
      _blockedUids = {
        ...fromArray,
        ...localSubcollection,
        ...serverUids.whereType<String>(),
      }..remove(uid);
      _loaded = true;
      _loadedUid = uid;
      await _userSubscription?.cancel();
      _userSubscription = userRef.snapshots().listen((snapshot) {
        if (uid != _myUid) return;
        final data = snapshot.data() ?? const <String, dynamic>{};
        final next = <String>{
          ...((data['blockedUsers'] as List?)?.whereType<String>() ?? const []),
          ...((data['blockedBy'] as List?)?.whereType<String>() ?? const []),
          ...localSubcollection,
        }..remove(uid);
        if (setEquals(next, _blockedUids)) return;
        _blockedUids = next;
        notifyListeners();
      });
      notifyListeners();
    } catch (e) {
      debugPrint('BlockedUsersService.ensureLoaded error: $e');
      try {
        final userRef = _db.collection('users').doc(uid);
        final userDoc = await userRef.get();
        final data = userDoc.data() ?? const <String, dynamic>{};
        final subSnap = await userRef.collection('blockedUsers').get();
        final localBlocks = <String>{
          ...((data['blockedUsers'] as List?)?.whereType<String>() ?? const []),
          ...((data['blockedBy'] as List?)?.whereType<String>() ?? const []),
          ...subSnap.docs.map((document) => document.id),
        }..remove(uid);
        _blockedUids = localBlocks;
        _loaded = true;
        _loadedUid = uid;
        await _userSubscription?.cancel();
        _userSubscription = userRef.snapshots().listen((snapshot) {
          if (uid != _myUid) return;
          final nextData = snapshot.data() ?? const <String, dynamic>{};
          final next = <String>{
            ...((nextData['blockedUsers'] as List?)?.whereType<String>() ?? const []),
            ...((nextData['blockedBy'] as List?)?.whereType<String>() ?? const []),
            ...subSnap.docs.map((document) => document.id),
          }..remove(uid);
          if (setEquals(next, _blockedUids)) return;
          _blockedUids = next;
          notifyListeners();
        });
        notifyListeners();
      } catch (fallbackError) {
        debugPrint('BlockedUsersService local fallback error: $fallbackError');
      }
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
      return true;
    }
  }

  // ---------- فلاتر الستايلات (تُستخدم داخل StreamBuilder) ----------

  /// فلترة منشورات/قصص/ريلز حسبها — تُعيد البث بعد تحميل قائمة الحظر
  Stream<List<T>> filteredByAuthor<T>(
      Stream<List<T>> source, String? Function(T item) authorIdOf) {
    final controller = StreamController<List<T>>();
    StreamSubscription<List<T>>? sourceSubscription;
    List<T>? latest;

    List<T> filterLatest() => latest!.where((item) {
          final author = authorIdOf(item);
          return author == null || author.isEmpty || !_blockedUids.contains(author);
        }).toList();

    void emitLatest() {
      if (latest != null && !controller.isClosed) controller.add(filterLatest());
    }

    controller.onListen = () {
      // نبدأ الاشتراك بمصدر البيانات فوراً بالتوازي مع تحميل قائمة الحظر،
      // بدل انتظار ensureLoaded (عدة طلبات شبكية) قبل بدء جلب المحتوى.
      var ready = false;
      List<T>? pendingLatest;

      ensureLoaded().whenComplete(() {
        ready = true;
        addListener(emitLatest);
        final pending = pendingLatest;
        pendingLatest = null;
        if (pending != null) {
          latest = pending;
          emitLatest();
        }
      });

      sourceSubscription = source.listen(
        (items) {
          if (ready) {
            latest = items;
            emitLatest();
          } else {
            pendingLatest = items;
          }
        },
        onError: controller.addError,
        onDone: controller.close,
      );
    };
    controller.onCancel = () async {
      removeListener(emitLatest);
      await sourceSubscription?.cancel();
    };
    return controller.stream;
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
      Stream<List<ChatRoomModel>> source, String myUid) {
    return filteredByAuthor(source, (room) {
        if (room.isGroup) return null;
        final others = room.participants.where((id) => id != myUid);
        final other = others.isEmpty ? null : others.first;
        return other;
      });
  }
}
