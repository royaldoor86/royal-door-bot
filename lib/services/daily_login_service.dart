import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'notifications_service.dart';

class DailyLoginService {
  static final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// استدعاء مكافأة تسجيل الدخول اليومي عبر الخادم لمنع تعديل الرصيد من العميل
  static Future<Map<String, dynamic>> claimDailyLogin() async {
    print("DailyLogin: Starting claim process");
    try {
      final callable = _functions.httpsCallable('claimDailyLogin');
      final response = await callable.call();

      // جدولة التذكير في الخلفية حتى لا تؤخر استلام المكافأة
      unawaited(NotificationsService.scheduleRoyalTreasureReminder()
          .catchError((_) {}));

      return Map<String, dynamic>.from(response.data);
    } on FirebaseFunctionsException catch (e) {
      print("DailyLogin: Cloud Function error: ${e.code} ${e.message}");
      if (e.code == 'already-exists') {
        throw 'already-exists';
      }
      rethrow;
    }
  }

  /// التحقق مما إذا كانت المكافأة جاهزة للاستلام
  static Future<bool> isRewardReady() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (!doc.exists) return false;

      final data = doc.data();
      if (data == null) return false;

      // دعم كلا الحقلين للتوافق بين Cloud Functions و Firestore Local logic
      final lastClaimed = data['lastClaimedAt'] as Timestamp? ??
          data['lastDailyLogin'] as Timestamp?;
      if (lastClaimed == null) return true;

        // The reward becomes available 24 hours after the previous claim.
        final elapsed = DateTime.now().toUtc().difference(lastClaimed.toDate().toUtc());
        return elapsed >= const Duration(hours: 24);
    } catch (e) {
      return false;
    }
  }

  /// مراقبة بيانات streak والنجوم 🪙 والرصيد والمستوى (ريل تايم)
  static Stream<DocumentSnapshot<Map<String, dynamic>>> userStream(String uid) {
    return _firestore.collection('users').doc(uid).snapshots();
  }
}
