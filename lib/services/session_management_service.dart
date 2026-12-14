import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';

/// خدمة موحدة لإدارة جلسات المستخدم والتعامل مع انتهاء الجلسة
class SessionManagementService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(
        app: Firebase.app(),
        region: 'us-central1',
      );

  static void _disableAppCheck() {
    try {
      // Try to disable App Check by accessing the Firebase app instance
      // This is a workaround since Firebase SDKs auto-enable App Check
      final app = Firebase.app();
      debugPrint('Firebase app initialized: ${app.name}');
    } catch (e) {
      debugPrint('Error accessing Firebase app: $e');
    }
  }

  static bool _isInitialized = false;

  static void _ensureInitialized() {
    if (!_isInitialized) {
      _disableAppCheck();
      _isInitialized = true;
    }
  }

  /// التأكد من وجود مستخدم مسجل الدخول
  static Future<User> requireAuthenticatedUser() async {
    _ensureInitialized();
    final currentUser = _auth.currentUser;
    if (currentUser != null) return currentUser;

    try {
      final restoredUser = await _auth.idTokenChanges().firstWhere(
            (user) => user != null,
          )
          .timeout(const Duration(seconds: 10));
      return restoredUser!;
    } catch (_) {
      // Convert session-restore failures into the same user-facing auth error.
    }

    throw 'يجب تسجيل الدخول أولاً';
  }

  /// تحديث بيانات المستخدم والتحقق من صلاحية الجلسة
  static Future<User> refreshAuthenticatedUser() async {
    final user = await requireAuthenticatedUser();
    await user.reload();
    final refreshedUser = _auth.currentUser;
    if (refreshedUser == null || refreshedUser.uid != user.uid) {
      throw 'انتهت جلسة تسجيل الدخول، يرجى تسجيل الدخول مجدداً';
    }
    final token = await refreshedUser.getIdToken(true);
    if (token == null || token.isEmpty) {
      throw 'تعذر التحقق من جلسة تسجيل الدخول';
    }
    await _auth.idTokenChanges().first.timeout(
          const Duration(seconds: 5),
          onTimeout: () => refreshedUser,
        );
    return refreshedUser;
  }

  /// Wait for Firebase Auth to publish the restored session before a callable request.
  static Future<User> waitForAuthenticatedUser() async {
    _ensureInitialized();
    final currentUser = _auth.currentUser;
    if (currentUser != null) return currentUser;

    try {
      final restoredUser = await _auth.idTokenChanges().firstWhere(
            (user) => user != null,
          )
          .timeout(const Duration(seconds: 10));
      return restoredUser!;
    } catch (_) {
      throw 'يجب تسجيل الدخول أولاً';
    }
  }

  /// تنفيذ دالة Cloud Functions مع معالجة انتهاء الجلسة تلقائياً
  static Future<T> executeWithSessionRetry<T>(
    String functionName,
    Map<String, dynamic> data, {
    Duration? timeout,
  }) async {
    final user = await refreshAuthenticatedUser();
    
    // تأكد من تحديث الـ token قبل الاستدعاء
    await user.getIdToken(true);
    debugPrint('ID Token retrieved for $functionName, user: ${user.uid}');
    
    HttpsCallable createCallable() => _functions.httpsCallable(
          functionName,
          options: HttpsCallableOptions(
            timeout: timeout ?? const Duration(seconds: 30),
          ),
        );

    var callable = createCallable();

    try {
      debugPrint('Calling $functionName with data: $data');
      final result = await callable.call(data);
      debugPrint('$functionName call successful');
      return result.data as T;
    } on FirebaseFunctionsException catch (error) {
      debugPrint('FirebaseFunctionsException in $functionName: ${error.code} - ${error.message}');
      debugPrint('Error details: ${error.details}');
      
      if (error.code != 'unauthenticated') rethrow;

      // محاولة إعادة المصادقة وتنفيذ الدالة مرة أخرى
      debugPrint('Attempting session retry for $functionName...');
      await user.reload();
      final restoredUser = _auth.currentUser;
      if (restoredUser == null || restoredUser.uid != user.uid) {
        debugPrint('Session retry failed: user changed or null');
        throw 'انتهت جلسة تسجيل الدخول، يرجى تسجيل الدخول مجدداً';
      }
      await restoredUser.getIdToken(true);
      debugPrint('Got new token after reload for user: ${restoredUser.uid}');
      await _auth.idTokenChanges().first.timeout(
        const Duration(seconds: 5),
        onTimeout: () => restoredUser,
          );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      
      callable = createCallable();
      final retryResult = await callable.call(data);
      debugPrint('$functionName retry successful');
      return retryResult.data as T;
    }
  }

  /// تنفيذ دالة Cloud Functions مع معالجة انتهاء الجلسة تلقائياً (بدون قيمة إرجاع)
  static Future<void> executeVoidWithSessionRetry(
    String functionName,
    Map<String, dynamic> data, {
    Duration? timeout,
  }) async {
    final user = await refreshAuthenticatedUser();
    
    // تأكد من تحديث الـ token قبل الاستدعاء
    await user.getIdToken(true);
    debugPrint('ID Token retrieved for $functionName, user: ${user.uid}');
    
    HttpsCallable createCallable() => _functions.httpsCallable(
          functionName,
          options: HttpsCallableOptions(
            timeout: timeout ?? const Duration(seconds: 30),
          ),
        );

    var callable = createCallable();

    try {
      debugPrint('Calling $functionName with data: $data');
      await callable.call(data);
      debugPrint('$functionName call successful');
    } on FirebaseFunctionsException catch (error) {
      debugPrint('FirebaseFunctionsException in $functionName: ${error.code} - ${error.message}');
      debugPrint('Error details: ${error.details}');
      
      if (error.code != 'unauthenticated') rethrow;

      // محاولة إعادة المصادقة وتنفيذ الدالة مرة أخرى
      debugPrint('Attempting session retry for $functionName...');
      await user.reload();
      final restoredUser = _auth.currentUser;
      if (restoredUser == null || restoredUser.uid != user.uid) {
        debugPrint('Session retry failed: user changed or null');
        throw 'انتهت جلسة تسجيل الدخول، يرجى تسجيل الدخول مجدداً';
      }
      await restoredUser.getIdToken(true);
      debugPrint('Got new token after reload for user: ${restoredUser.uid}');
      await _auth.idTokenChanges().first.timeout(
        const Duration(seconds: 5),
        onTimeout: () => restoredUser,
          );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      
      callable = createCallable();
      await callable.call(data);
      debugPrint('$functionName retry successful');
    }
  }
}