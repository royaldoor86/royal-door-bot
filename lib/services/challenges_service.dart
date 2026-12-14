import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

class ChallengesService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');

  // أنواع التحديات اليومية
  static const String typeChat = 'chat_messages';
  static const String typeGift = 'send_gifts';
  static const String typeRoomTime = 'room_stay_time';
  static const String typeFollow = 'new_follows';
  static const String typeLike = 'give_likes';

  /// تحديث التقدم في تحدي معين بشكل حقيقي (Real-time tracking)
  static Future<void> updateProgress(String type, {int increment = 1}) async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final callable = _functions.httpsCallable(
          'claimDailyChallengeProgress');
      await callable.call({'type': type, 'increment': increment});
    } catch (e) {
      print("Error updating challenge progress: $e");
    }
  }


  /// الاستماع للتحديات العامة (من الإدارة)
  static Stream<QuerySnapshot<Map<String, dynamic>>> challengesStream() {
    return _firestore
        .collection('challenges')
        .where('isActive', isEqualTo: true)
        .snapshots();
  }

  /// استلام مكافأة تحدي عام عبر Cloud Function
  static Future<void> claimChallengeReward(Map<String, dynamic> data) async {
    final callable = _functions.httpsCallable('claimChallengeReward');
    await callable.call(data);
  }

  /// إدارة التحديات (للأدمن)
  static Future<Map<String, dynamic>> manageChallenge(
      Map<String, dynamic> data) async {
    final callable = _functions.httpsCallable('manageChallenge');
    final result = await callable.call(data);
    return Map<String, dynamic>.from(result.data);
  }

  /// تحديث مستوى/خبرة المستخدم (للأدمن)
  static Future<Map<String, dynamic>> updateUserLevelXP(
      {String? uid, int? stars, int? xp, int? level}) async {
    final callable = _functions.httpsCallable('updateUserPointsXP');
    final result = await callable.call({
      'uid': uid,
      'stars': stars,
      'stars': stars, // Legacy sync
      'xp': xp,
      'level': level,
    });
    return Map<String, dynamic>.from(result.data);
  }

  /// الاستماع لتقدم المستخدم اليومي (للعرض في الواجهة)
  static Stream<DocumentSnapshot<Map<String, dynamic>>> userDailyProgressStream(
      String uid) {
    final today = DateTime.now();
    final dateId = "${today.year}-${today.month}-${today.day}";
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('daily_challenges_progress')
        .doc(dateId)
        .snapshots();
  }
}
