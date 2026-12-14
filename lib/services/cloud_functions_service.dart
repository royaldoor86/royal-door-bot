import 'package:cloud_functions/cloud_functions.dart';

class CloudFunctionsService {
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  /// منح مكافأة توثيق مزود الحساب مرة واحدة عبر الخادم.
  Future<Map<String, dynamic>> claimVerificationReward(String provider) async {
    try {
      final callable = _functions.httpsCallable('claimVerificationReward');
      final response = await callable.call({'provider': provider});
      return Map<String, dynamic>.from(response.data);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// استلام مكافأة تسجيل الدخول اليومي
  Future<Map<String, dynamic>> claimDailyReward() async {
    try {
      final HttpsCallable callable =
          _functions.httpsCallable('claimDailyReward');
      final response = await callable.call();
      return Map<String, dynamic>.from(response.data);
    } on FirebaseFunctionsException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// دالة لإضافة نجوم 🪙 للمستخدم عبر السيرفر (أكثر أماناً)
  Future<bool> addCoins(String uid, int amount) async {
    try {
      final HttpsCallable callable =
          _functions.httpsCallable('updateUserStars');
      final response = await callable.call({
        'uid': uid,
        'amount': amount,
      });
      return response.data['success'] ?? false;
    } catch (e) {
      print('خطأ في استدعاء الفنكشن (addStars): $e');
      return false;
    }
  }

  /// دالة لإرسال إشعار لمستخدم معين عبر السيرفر
  Future<void> sendNotification({
    required String targetUid,
    required String title,
    required String body,
    String type = 'general',
    Map<String, String>? additionalData,
  }) async {
    try {
      final HttpsCallable callable =
          _functions.httpsCallable('sendPushNotification');
      await callable.call({
        'targetUid': targetUid,
        'title': title,
        'body': body,
        'type': type,
        'additionalData': additionalData,
      });
    } catch (e) {
      print('خطأ في إرسال الإشعار: $e');
    }
  }

}
