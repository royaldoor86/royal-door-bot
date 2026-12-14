import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'dart:async';
import 'dart:math';
import 'firestore_service.dart';
import '../models/user_model.dart';
import '../models/country_config.dart';
import '../core/constants/countries.dart';
import '../core/constants/otp_error_codes.dart';
import 'user_bootstrap_service.dart';
import 'fcm_service.dart';
import 'account_linking_service.dart';
import 'ad_manager.dart';

/// استثناء OTP محسّن مع دعم الدول
class OTPException implements Exception {
  final String message;
  final String? code;
  final String? countryCode;
  final String? details;
  final dynamic originalError;
  final StackTrace? stackTrace;

  OTPException(
    this.message, {
    this.code,
    this.countryCode,
    this.details,
    this.originalError,
    this.stackTrace,
  });

  @override
  String toString() => 'OTPException[$code]: $message';

  /// الحصول على رسالة الخطأ مترجمة
  String getLocalizedMessage({String language = 'ar'}) {
    if (code != null) {
      return OTPErrorMessages.getMessageWithContext(
        code!,
        language: language,
        countryName: countryCode != null &&
                CountriesDatabase.getCountry(countryCode!) != null
            ? CountriesDatabase.getCountry(countryCode!)!.countryName
            : null,
      );
    }
    return message;
  }
}

/// نموذج بيانات OTP محسّن
class OTPData {
  final bool verified;
  final int remainingSeconds;
  final String? phoneNumber;
  final String? countryCode;
  final int verifyAttempts;
  final int maxVerifyAttempts;
  final bool exists;
  final String? provider;
  final DateTime? sentAt;
  final DateTime? expiresAt;

  OTPData({
    required this.verified,
    required this.remainingSeconds,
    this.phoneNumber,
    this.countryCode,
    required this.verifyAttempts,
    required this.maxVerifyAttempts,
    required this.exists,
    this.provider,
    this.sentAt,
    this.expiresAt,
  });

  factory OTPData.fromMap(Map<String, dynamic> map) {
    return OTPData(
      verified: map['verified'] ?? false,
      remainingSeconds: map['remainingSeconds'] ?? 0,
      phoneNumber: map['phoneNumber'],
      countryCode: map['countryCode'],
      verifyAttempts: map['verifyAttempts'] ?? 0,
      maxVerifyAttempts: map['maxVerifyAttempts'] ?? 5,
      exists: map['exists'] ?? false,
      provider: map['provider'],
      sentAt: map['sentAt'] != null ? DateTime.parse(map['sentAt']) : null,
      expiresAt:
          map['expiresAt'] != null ? DateTime.parse(map['expiresAt']) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'verified': verified,
      'remainingSeconds': remainingSeconds,
      'phoneNumber': phoneNumber,
      'countryCode': countryCode,
      'verifyAttempts': verifyAttempts,
      'maxVerifyAttempts': maxVerifyAttempts,
      'exists': exists,
      'provider': provider,
      'sentAt': sentAt?.toIso8601String(),
      'expiresAt': expiresAt?.toIso8601String(),
    };
  }

  /// هل OTP قريب من الانتهاء؟
  bool isExpiringSoon() {
    return remainingSeconds > 0 && remainingSeconds <= 60;
  }

  /// هل OTP منتهي؟
  bool isExpired() {
    return remainingSeconds <= 0;
  }

  /// الحصول على الوقت المتبقي بصيغة MM:SS
  String getFormattedTime() {
    if (remainingSeconds <= 0) return '00:00';
    int minutes = remainingSeconds ~/ 60;
    int seconds = remainingSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirestoreService _firestoreService = FirestoreService();
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: kIsWeb 
        ? '836724893984-2f36ur8vnm80b16b5gio6no3rtc3p756.apps.googleusercontent.com' 
        : null,
  );
  late FirebaseFunctions _functions;

  // متغيرات OTP المحسنة
  Timer? _statusTimer;
  int _remainingSeconds = 0;
  String? _currentCountryCode;
  String? _currentPhoneNumber;
  String? _currentVerificationId;
  int? _forceResendingToken;
  int _verifyAttempts = 0;
  int _maxVerifyAttempts = 5;
  DateTime? _lastOTPSendTime;
  DateTime? _otpExpiresAt;

  // Streams لـ OTP
  late StreamController<int> _remainingTimeController;
  late StreamController<OTPData> _otpStatusController;

  AuthService() {
    _initializeFirebase();
  }

  void _initializeFirebase() {
    _functions = FirebaseFunctions.instance;
    _remainingTimeController = StreamController<int>.broadcast();
    _otpStatusController = StreamController<OTPData>.broadcast();

    // Handle OAuth Redirect Results for Web (Google, Facebook, etc.)
    if (kIsWeb) {
      _auth.getRedirectResult().then((result) async {
        if (result.user != null) {
          debugPrint("✅ OAuth Redirect Login Success: ${result.user?.email} (Provider: ${result.credential?.providerId})");
          await UserBootstrapService.bootstrapUser();
          await FcmService.registerTokenForCurrentUser();
        }
      }).catchError((e) {
        debugPrint("❌ OAuth Redirect Login Error: $e");
      });
    }
  }

  /// Stream لمراقبة الوقت المتبقي
  Stream<int> get remainingTimeStream => _remainingTimeController.stream;

  /// Stream لمراقبة حالة OTP
  Stream<OTPData> get otpStatusStream => _otpStatusController.stream;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<void> signOut() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).update({
          'isOnline': false,
          'lastSeen': FieldValue.serverTimestamp(),
        });
      }
      await FcmService.unregisterTokenForCurrentUser();
      await _googleSignIn.signOut();
      await FacebookAuth.instance.logOut();
      await _auth.signOut();
      // إعادة تعيين AdManager للمستخدم الجديد
      AdManager().reset();
    } catch (e) {
      debugPrint("SignOut Error: $e");
    }
  }

  Future<User?> registerWithEmail(
      String email, String password, String name) async {
    try {
      // التحقق من صحة البريد الإلكتروني
      final isValid = await AccountLinkingService.validateAuthProvider(
        providerType: 'email',
        email: email,
      );
      
      if (!isValid) {
        debugPrint("❌ البريد الإلكتروني غير صالح");
        return null;
      }

      // التحقق من وجود حساب وهمي
      final isFake = await AccountLinkingService.isFakeAccount(email: email);
      if (isFake) {
        debugPrint("❌ الحساب محظور أو وهمي");
        return null;
      }

      // التحقق من وجود حساب موحد بالبريد الإلكتروني
      final existingAccountId = await AccountLinkingService.getUnifiedAccountId(
        email: email,
      );

      if (existingAccountId != null) {
        debugPrint("⚠️ البريد الإلكتروني مسجل مسبقاً في حساب موحد");
        return null;
      }

      final result = await _auth.createUserWithEmailAndPassword(
          email: email, password: password);
      final user = result.user;
      if (user != null) {
        final randomRoyalId =
            (10000000 + Random().nextInt(90000000)).toString();
        final newUser = UserModel(
            uid: user.uid, royalId: randomRoyalId, name: name, email: email);
        await _firestoreService.saveUser(newUser);
        
        // معالجة توحيد الحسابات
        await AccountLinkingService.handleSignInAndLinkAccounts(
          email: email,
          provider: 'email',
          providerDetails: {
            'displayName': name,
            'providerId': 'password',
          },
        );
        
        await UserBootstrapService.bootstrapUser();
        await FcmService.registerTokenForCurrentUser();
      }
      return user;
    } catch (e) {
      debugPrint("Register Error: $e");
      return null;
    }
  }

  Future<String?> loginWithGoogle() async {
    try {
      debugPrint('🚀🚀🚀 loginWithGoogle START - Platform: ${kIsWeb ? "Web" : "Mobile"}');
      debugPrint('🔍 Firebase Auth state: ${FirebaseAuth.instance.currentUser}');
      
      if (kIsWeb) {
        debugPrint('🌐 Web platform detected');
        // Check if we're returning from a redirect
        debugPrint('🔄 Checking for redirect result...');
        final user = await _handleRedirectResult();
        if (user != null) {
          debugPrint("✅✅✅ Google Sign In successful from redirect: ${user.email}");
          
          // معالجة توحيد الحسابات
          await AccountLinkingService.handleSignInAndLinkAccounts(
            email: user.email,
            provider: 'google',
            providerDetails: {
              'displayName': user.displayName,
              'photoURL': user.photoURL,
              'providerId': 'google.com',
            },
          );
          
          await UserBootstrapService.bootstrapUser();
          await FcmService.registerTokenForCurrentUser();
          return null;
        }
        
        GoogleAuthProvider googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');
        
        try {
          final userCredential = await _auth.signInWithPopup(googleProvider);
          if (userCredential.user != null) {
            await AccountLinkingService.handleSignInAndLinkAccounts(
              email: userCredential.user?.email,
              provider: 'google',
              providerDetails: {
                'displayName': userCredential.user?.displayName,
                'photoURL': userCredential.user?.photoURL,
                'providerId': 'google.com',
              },
            );
            await UserBootstrapService.bootstrapUser();
            await FcmService.registerTokenForCurrentUser();
            return null;
          }
          return "فشل تسجيل الدخول";
        } catch (popupError) {
          debugPrint("❌ Popup failed, trying redirect...");
          await _auth.signInWithRedirect(googleProvider);
          return null;
        }
      } else {
        debugPrint("📱 Mobile platform detected");
        // Fix: Don't hang on signOut if it fails
        try {
          await _googleSignIn.signOut();
        } catch (_) {}

        final googleUser = await _googleSignIn.signIn();
        if (googleUser == null) return "CANCELLED";

        final googleAuth = await googleUser.authentication;
        final credential = GoogleAuthProvider.credential(
            accessToken: googleAuth.accessToken, idToken: googleAuth.idToken);
        
        await _auth.signInWithCredential(credential);
        
        if (_auth.currentUser != null) {
          await AccountLinkingService.handleSignInAndLinkAccounts(
            email: _auth.currentUser?.email,
            provider: 'google',
            providerDetails: {
              'displayName': _auth.currentUser?.displayName,
              'photoURL': _auth.currentUser?.photoURL,
              'providerId': 'google.com',
            },
          );
        }
        
        await UserBootstrapService.bootstrapUser();
        await FcmService.registerTokenForCurrentUser();
        return null;
      }
    } catch (e) {
      debugPrint("❌ Google Sign In Error: $e");
      return "فشل تسجيل الدخول بـ Google: ${e.toString()}";
    }
  }

  /// Handle redirect result from OAuth providers
  Future<User?> _handleRedirectResult() async {
    try {
      final result = await _auth.getRedirectResult();
      if (result.user != null) {
        debugPrint("✅ Redirect result found: ${result.user?.email}");
        return result.user;
      }
      return null;
    } catch (e) {
      debugPrint("❌ Error handling redirect result: $e");
      return null;
    }
  }

  Future<String?> loginWithFacebook() async {
    try {
      debugPrint('🚀 loginWithFacebook - Platform: ${kIsWeb ? "Web" : "Mobile"}');
      
      if (kIsWeb) {
        // Check if we're returning from a redirect
        final user = await _handleRedirectResult();
        if (user != null) {
          debugPrint("✅ Facebook Sign In successful from redirect: ${user.email}");
          
          // معالجة توحيد الحسابات
          await AccountLinkingService.handleSignInAndLinkAccounts(
            email: user.email,
            provider: 'facebook',
            providerDetails: {
              'displayName': user.displayName,
              'photoURL': user.photoURL,
              'providerId': 'facebook.com',
            },
          );
          
          await UserBootstrapService.bootstrapUser();
          await FcmService.registerTokenForCurrentUser();
          return null;
        }
        
        // On web, use popup first
        FacebookAuthProvider facebookProvider = FacebookAuthProvider();
        facebookProvider.addScope('public_profile');
        facebookProvider.addScope('email');
        
        debugPrint("🚀 Attempting Facebook Sign In with popup...");
        debugPrint("🔍 Current URL: ${Uri.base}");
        
        try {
          final userCredential = await _auth.signInWithPopup(facebookProvider);
          debugPrint("✅ Facebook Sign In successful with popup: ${userCredential.user?.email}");
          debugPrint("✅ User UID: ${userCredential.user?.uid}");
          
          // معالجة توحيد الحسابات
          await AccountLinkingService.handleSignInAndLinkAccounts(
            email: userCredential.user?.email,
            provider: 'facebook',
            providerDetails: {
              'displayName': userCredential.user?.displayName,
              'photoURL': userCredential.user?.photoURL,
              'providerId': 'facebook.com',
            },
          );
          
          await UserBootstrapService.bootstrapUser();
          await FcmService.registerTokenForCurrentUser();
          return null;
        } catch (popupError) {
          debugPrint("❌ Popup failed: $popupError");
          debugPrint("❌ Popup error type: ${popupError.runtimeType}");
          // Fallback to redirect if popup fails
          try {
            debugPrint("🔄 Trying redirect as fallback...");
            await _auth.signInWithRedirect(facebookProvider);
            debugPrint("✅ Facebook Sign In redirect initiated");
            return null; // Page will redirect
          } catch (redirectError) {
            debugPrint("❌ Redirect also failed: $redirectError");
            debugPrint("❌ Redirect error type: ${redirectError.runtimeType}");
            return "فشل تسجيل الدخول بـ Facebook. تأكد من إضافة النطاق في Firebase Console.";
          }
        }
      } else {
        // On mobile, use the standard Facebook Auth SDK
        debugPrint("🚀 Mobile Facebook Sign In");
        
        final LoginResult result = await FacebookAuth.instance.login(
          permissions: ['public_profile', 'email'],
          loginBehavior: kIsWeb ? LoginBehavior.webOnly : LoginBehavior.nativeWithFallback,
        );
        
        debugPrint("📱 Facebook login status: ${result.status}");
        
        if (result.status == LoginStatus.cancelled) return "CANCELLED";
        
        if (result.status == LoginStatus.failed) {
          debugPrint("❌ Facebook failed: ${result.message}");
          return "فشل فيسبوك: ${result.message}\nملاحظة: يرجى التأكد من أن معرف التطبيق (2916705702010542) صالح في لوحة تحكم مطوري فيسبوك.";
        }
        
        if (result.accessToken == null) {
          return "فشل الحصول على رمز الوصول من فيسبوك";
        }

        debugPrint("🔑 Facebook Access Token obtained: ${result.accessToken!.token.substring(0, 10)}...");
        final OAuthCredential credential =
            FacebookAuthProvider.credential(result.accessToken!.token);

        debugPrint("🔐 Attempting Firebase sign in with Facebook credential...");
        try {
          await _auth.signInWithCredential(credential);
          debugPrint("✅ Firebase sign in successful!");
        } catch (firebaseError) {
          debugPrint("❌ Firebase sign in error: $firebaseError");
          rethrow;
        }
        
        // معالجة توحيد الحسابات
        await AccountLinkingService.handleSignInAndLinkAccounts(
          email: _auth.currentUser?.email,
          provider: 'facebook',
          providerDetails: {
            'displayName': _auth.currentUser?.displayName,
            'photoURL': _auth.currentUser?.photoURL,
            'providerId': 'facebook.com',
          },
        );
        
        await UserBootstrapService.bootstrapUser();
        await FcmService.registerTokenForCurrentUser();
        
        debugPrint("✅ تم تسجيل الدخول بفيسبوك بنجاح");
        return null;
      }
    } on FirebaseAuthException catch (e) {
      debugPrint("❌ خطأ Firebase في تسجيل دخول فيسبوك: ${e.code}");
      debugPrint("❌ خطأ Firebase التفاصيل: ${e.message}");
      debugPrint("❌ خطأ Firebase الكامل: $e");
      if (e.code == 'account-exists-with-different-credential') {
        return "هذا الحساب مسجل مسبقاً بطريقة دخول أخرى. يرجى تسجيل الدخول بنفس الطريقة السابقة لفتح نفس الحساب الموحد.";
      } else if (e.code == 'invalid-credential') {
        return "بيانات الاعتماد غير صالحة. يرجى المحاولة مرة أخرى.\nملاحظة: تأكد من إضافة Facebook App ID الجديد (2916705702010542) إلى Firebase Console.";
      } else if (e.code == 'user-disabled') {
        return "تم تعطيل هذا الحساب. يرجى التواصل مع الدعم الفني.";
      } else if (e.code == 'operation-not-allowed') {
        return "تسجيل الدخول بـ Facebook غير مفعل حالياً.";
      }
      return "فشل تسجيل الدخول: ${e.message ?? 'خطأ غير معروف'}";
    } catch (e) {
      debugPrint("🔥 خطأ استثنائي في فيسبوك: $e");
      debugPrint("🔥 Error type: ${e.runtimeType}");
      
      // تحسين رسائل الخطأ بناءً على نوع الخطأ
      String errorMessage = "خطأ غير متوقع";
      
      if (e.toString().contains('network') || e.toString().contains('اتصال')) {
        errorMessage = "فشل الاتصال بالخادم. يرجى التحقق من اتصال الإنترنت.";
      } else if (e.toString().contains('timeout') || e.toString().contains('انتهاء')) {
        errorMessage = "انتهت مهلة الاتصال. يرجى المحاولة مرة أخرى.";
      } else if (e.toString().contains('cancelled') || e.toString().contains('إلغاء')) {
        return "CANCELLED";
      } else {
        errorMessage = "خطأ غير متوقع: ${e.toString()}";
      }
      
      return errorMessage;
    }
  }

  // الدوال المساعدة
  Future<bool> refreshEmailVerified() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return false;
      await user.reload();
      return _auth.currentUser?.emailVerified ?? false;
    } catch (e) {
      return false;
    }
  }

  Future<String?> sendVerificationEmailAgain() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return "لا يوجد مستخدم مسجل";
      await user.sendEmailVerification();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(FirebaseAuthException e) onVerificationFailed,
    required Function(PhoneAuthCredential credential) onVerificationCompleted,
  }) async {
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      verificationCompleted: onVerificationCompleted,
      verificationFailed: onVerificationFailed,
      codeSent: (String verificationId, int? resendToken) =>
          onCodeSent(verificationId),
      codeAutoRetrievalTimeout: (String verificationId) {},
    );
  }

  Future<User?> signInWithPhone(String verificationId, String smsCode, String phoneNumber) async {
    try {
      // التحقق من صحة رقم الهاتف
      final isValid = await AccountLinkingService.validateAuthProvider(
        providerType: 'phone',
        phoneNumber: phoneNumber,
      );
      
      if (!isValid) {
        debugPrint("❌ رقم الهاتف غير صالح");
        return null;
      }

      // التحقق من وجود حساب وهمي
      final isFake = await AccountLinkingService.isFakeAccount(phoneNumber: phoneNumber);
      if (isFake) {
        debugPrint("❌ رقم الهاتف محظور أو وهمي");
        return null;
      }

      final credential = PhoneAuthProvider.credential(
          verificationId: verificationId, smsCode: smsCode);
      final result = await _auth.signInWithCredential(credential);
      
      if (result.user != null) {
        // معالجة توحيد الحسابات
        await AccountLinkingService.handleSignInAndLinkAccounts(
          phoneNumber: phoneNumber,
          provider: 'phone',
          providerDetails: {
            'phoneNumber': phoneNumber,
            'providerId': 'phone',
          },
        );
        
        await UserBootstrapService.bootstrapUser();
        await FcmService.registerTokenForCurrentUser();
      }
      
      return result.user;
    } catch (e) {
      debugPrint("Phone Sign In Error: $e");
      return null;
    }
  }

  Future<void> updateVerifiedPhoneNumber(String phoneNumber) async {
    try {
      final user = _auth.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'phoneNumber': phoneNumber,
          'phoneVerified': true,
          'phoneVerifiedAt': FieldValue.serverTimestamp(),
          'twoFactorEnabled': true, // تفعيل 2FA تلقائياً عند ربط الهاتف
        });
      }
    } catch (e) {
      debugPrint("Error updating phone: $e");
    }
  }

  // اسم بديل للتوافق مع صفحات قديمة
  Future<void> updateUserPhoneNumber(String phoneNumber) =>
      updateVerifiedPhoneNumber(phoneNumber);

  /// ==================== دوال OTP المحسنة ====================

  /// إرسال OTP إلى رقم الهاتف مع دعم الدول
  Future<int> sendOTP(String phoneNumber,
      {String? countryCode, bool allowAnonymous = false}) async {
    try {
      if (!allowAnonymous) {
        _validateAuthentication();
      }

      // اكتشاف كود الدولة إذا لم يتم توفيره
      countryCode ??= _detectCountryCode(phoneNumber);

      if (countryCode == null) {
        throw OTPException(
          'لم يتم تحديد الدولة',
          code: OTPErrorCode.invalidCountryCode,
        );
      }

      // الحصول على بيانات الدولة (دعم الرمز المختصر ومفتاح الاتصال)
      CountryConfig? country = CountriesDatabase.getCountry(countryCode);
      if (country == null && countryCode.startsWith('+')) {
        country = CountriesDatabase.getCountryByDialCode(countryCode);
      }

      if (country == null) {
        throw OTPException(
          'الدولة المحددة ($countryCode) غير مدعومة حالياً ⚠️',
          code: OTPErrorCode.unsupportedCountry,
          countryCode: countryCode,
        );
      }

      // التحقق من صحة رقم الهاتف
      if (!country.isValidPhoneNumber(phoneNumber)) {
        throw OTPException(
          OTPErrorMessages.getMessage(OTPErrorCode.invalidPhoneFormat,
              countryName: country.countryName),
          code: OTPErrorCode.invalidPhoneFormat,
          countryCode: countryCode,
        );
      }

      // تنسيق رقم الهاتف
      final formattedPhone = country.formatPhoneNumber(phoneNumber);

      // فحص التحديث الزمني (مكافحة الرسائل المتكررة)
      _checkRateLimit();

      // استخدام Firebase Auth Phone مباشرة بدلاً من الدالة السحابية
      await _auth.verifyPhoneNumber(
        phoneNumber: formattedPhone,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // يتم استدعاؤها تلقائياً على Android عند التحقق التلقائي
          debugPrint("✅ التحقق التلقائي من رقم الهاتف");
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint("❌ فشل التحقق من رقم الهاتف: ${e.code}");

          throw OTPException(
            _getPhoneAuthErrorMessage(e.code),
            code: OTPErrorCode.providerError,
            details: e.message,
          );
        },
        codeSent: (String verificationId, int? forceResendingToken) {
          debugPrint("✅ تم إرسال رمز التحقق");
          _currentVerificationId = verificationId;
          _forceResendingToken = forceResendingToken;
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          debugPrint("⏰ انتهت مهلة الاسترجاع التلقائي");
          _currentVerificationId = verificationId;
        },
        timeout: const Duration(seconds: 60),
      );

      // تحديث الحالة
      _currentCountryCode = countryCode;
      _currentPhoneNumber = formattedPhone;
      _verifyAttempts = 0;
      _maxVerifyAttempts = 5;
      _lastOTPSendTime = DateTime.now();
      _otpExpiresAt = DateTime.now().add(const Duration(seconds: 300));

      // بدء مراقبة الوقت
      _startTimerMonitoring(300);

      return 300; // 5 دقائق افتراضياً
    } on OTPException {
      rethrow;
    } catch (e) {
      throw OTPException(
        OTPErrorMessages.getMessage(OTPErrorCode.unknownError),
        code: OTPErrorCode.unknownError,
        details: e.toString(),
      );
    }
  }

  /// الحصول على رسالة خطأ مناسبة لرمز خطأ Phone Auth
  String _getPhoneAuthErrorMessage(String code) {
    switch (code) {
      case 'invalid-phone-number':
        return 'رقم الهاتف غير صحيح';
      case 'credential-already-in-use':
        return 'رقم الهاتف مرتبط مسبقاً بحساب آخر. لم يتم إنشاء حساب جديد أو نقل بيانات الحساب.';
      case 'provider-already-linked':
        return 'رقم الهاتف مرتبط بهذا الحساب مسبقاً';
      case 'too-many-requests':
        return 'تم تجاوز الحد الأقصى للمحاولات. يرجى المحاولة لاحقاً';
      case 'quota-exceeded':
        return 'تجاوزت الحد المسموح للرسائل';
      case 'user-disabled':
        return 'تم تعطيل هذا الحساب';
      default:
        return 'فشل إرسال رمز التحقق: $code';
    }
  }

  /// التحقق من رمز OTP
  Future<bool> verifyOTP(String otp, {bool allowAnonymous = false}) async {
    try {
      if (!allowAnonymous) {
        _validateAuthentication();
      }

      if (otp.isEmpty || otp.length != 6 || !RegExp(r'^\d{6}$').hasMatch(otp)) {
        throw OTPException(
          OTPErrorMessages.getMessage(OTPErrorCode.invalidOTPFormat),
          code: OTPErrorCode.invalidOTPFormat,
          countryCode: _currentCountryCode,
        );
      }

      // فحص محاولات التحقق
      if (_verifyAttempts >= _maxVerifyAttempts) {
        throw OTPException(
          OTPErrorMessages.getMessageWithContext(
            OTPErrorCode.maxAttemptsExceeded,
            attemptsRemaining: 0,
          ),
          code: OTPErrorCode.maxAttemptsExceeded,
          countryCode: _currentCountryCode,
        );
      }

      // فحص انتهاء الصلاحية
      if (_otpExpiresAt != null && DateTime.now().isAfter(_otpExpiresAt!)) {
        throw OTPException(
          OTPErrorMessages.getMessage(OTPErrorCode.otpExpired),
          code: OTPErrorCode.otpExpired,
          countryCode: _currentCountryCode,
        );
      }

      // استخدام Firebase Auth Phone مباشرة للتحقق من الرمز
      if (_currentVerificationId == null) {
        throw OTPException(
          'لم يتم إرسال رمز التحقق بعد',
          code: OTPErrorCode.otpNotSent,
        );
      }

      final credential = PhoneAuthProvider.credential(
        verificationId: _currentVerificationId!,
        smsCode: otp,
      );

      try {
        final currentUser = _auth.currentUser;
        final shouldLinkToCurrentUser = !allowAnonymous && currentUser != null;
        final User? verifiedUser;

        if (shouldLinkToCurrentUser) {
          final result = await currentUser.linkWithCredential(credential);
          verifiedUser = result.user;

          // Keep the app's account-linking metadata in sync with Firebase Auth.
          await AccountLinkingService.linkAuthProvider(
            primaryUid: verifiedUser!.uid,
            providerType: 'phone',
            phoneNumber: _currentPhoneNumber,
            providerId: 'phone',
            additionalDetails: {
              'phoneNumber': _currentPhoneNumber,
              'countryCode': _currentCountryCode,
              'providerId': 'phone',
            },
          );
          await updateVerifiedPhoneNumber(_currentPhoneNumber!);
        } else {
          final result = await _auth.signInWithCredential(credential);
          verifiedUser = result.user;

          if (verifiedUser != null) {
            await AccountLinkingService.handleSignInAndLinkAccounts(
              phoneNumber: _currentPhoneNumber,
              provider: 'phone',
              providerDetails: {
                'phoneNumber': _currentPhoneNumber,
                'countryCode': _currentCountryCode,
                'providerId': 'phone',
              },
            );
          }
        }

        _stopTimerMonitoring();
        _verifyAttempts = 0;

        if (!shouldLinkToCurrentUser && verifiedUser != null) {
          await UserBootstrapService.bootstrapUser();
          await FcmService.registerTokenForCurrentUser();
        }
        
        return true;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'invalid-verification-code' ||
            e.code == 'session-expired') {
          _verifyAttempts++;
        }
        throw OTPException(
          _getPhoneAuthErrorMessage(e.code),
          code: e.code,
          countryCode: _currentCountryCode,
          details: e.message,
        );
      }
    } on OTPException {
      rethrow;
    } catch (e, stackTrace) {
      if (e is OTPException) rethrow;
      throw OTPException(
        'فشل في التحقق: ${e.toString()}',
        code: OTPErrorCode.unknownError,
        countryCode: _currentCountryCode,
        originalError: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// الحصول على حالة OTP
  Future<OTPData> checkOTPStatus() async {
    try {
      _validateAuthentication();

      final callable = _functions.httpsCallable('checkOTPStatus');
      final result = await callable.call({
        'countryCode': _currentCountryCode,
      });

      final responseData = result.data as Map<String, dynamic>;
      final data = OTPData.fromMap(responseData);

      // تحديث الحالة المحلية
      if (data.remainingSeconds > 0) {
        _remainingSeconds = data.remainingSeconds;
        _remainingTimeController.add(_remainingSeconds);
      }

      _otpStatusController.add(data);

      return data;
    } on FirebaseFunctionsException catch (e) {
      throw OTPException(
        e.message ?? 'خطأ في الحصول على الحالة',
        code: _mapFirebaseErrorCode(e.code),
        countryCode: _currentCountryCode,
        originalError: e,
      );
    } catch (e, stackTrace) {
      if (e is OTPException) rethrow;
      throw OTPException(
        'فشل في فحص الحالة: ${e.toString()}',
        code: OTPErrorCode.unknownError,
        countryCode: _currentCountryCode,
        originalError: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// إعادة إرسال OTP
  Future<int> resendOTP({bool allowAnonymous = false}) async {
    try {
      if (!allowAnonymous) {
        _validateAuthentication();
      }

      if (_currentPhoneNumber == null || _currentCountryCode == null) {
        throw OTPException(
          'لم يتم إرسال أي رمز سابقاً',
          code: OTPErrorCode.otpNotSent,
        );
      }

      // فحص التحديث الزمني
      _checkRateLimitForResend();

      // استخدام Firebase Auth Phone مباشرة لإعادة الإرسال
      await _auth.verifyPhoneNumber(
        phoneNumber: _currentPhoneNumber!,
        forceResendingToken: _forceResendingToken,
        verificationCompleted: (PhoneAuthCredential credential) async {
          debugPrint("✅ التحقق التلقائي من رقم الهاتف");
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint("❌ فشل إعادة إرسال رمز التحقق: ${e.code}");
          throw OTPException(
            _getPhoneAuthErrorMessage(e.code),
            code: OTPErrorCode.providerError,
            details: e.message,
          );
        },
        codeSent: (String verificationId, int? forceResendingToken) {
          debugPrint("✅ تم إعادة إرسال رمز التحقق");
          _currentVerificationId = verificationId;
          _forceResendingToken = forceResendingToken;
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          debugPrint("⏰ انتهت مهلة الاسترجاع التلقائي");
          _currentVerificationId = verificationId;
        },
        timeout: const Duration(seconds: 60),
      );

      _verifyAttempts = 0;
      _lastOTPSendTime = DateTime.now();
      _otpExpiresAt = DateTime.now().add(const Duration(seconds: 300));

      _startTimerMonitoring(300);

      return 300; // 5 دقائق افتراضياً
    } on OTPException {
      rethrow;
    } catch (e, stackTrace) {
      if (e is OTPException) rethrow;
      throw OTPException(
        'فشل في إعادة الإرسال: ${e.toString()}',
        code: OTPErrorCode.unknownError,
        countryCode: _currentCountryCode,
        originalError: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// ==================== دوال مساعدة OTP ====================

  /// التحقق من المصادقة
  void _validateAuthentication() {
    if (!_isUserLoggedIn()) {
      throw OTPException(
        OTPErrorMessages.getMessage(OTPErrorCode.unauthenticated),
        code: OTPErrorCode.unauthenticated,
      );
    }
  }

  /// التحقق من تسجيل الدخول
  bool _isUserLoggedIn() {
    return _auth.currentUser != null;
  }

  /// اكتشاف كود الدولة من رقم الهاتف
  String? _detectCountryCode(String phoneNumber) {
    String cleaned = phoneNumber.replaceAll(RegExp(r'[\s\-\(\)]'), '');

    if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1);
    }

    // البحث عن رمز الدول المطابق
    for (final country in CountriesDatabase.getAllCountries()) {
      final dialCode = country.dialCode.replaceAll('+', '');
      if (cleaned.startsWith(dialCode)) {
        return country.countryCode;
      }
    }

    return null;
  }

  /// فحص التحديث الزمني منع الطلبات المتكررة
  void _checkRateLimit({int delaySeconds = 30}) {
    if (_lastOTPSendTime != null) {
      final elapsed = DateTime.now().difference(_lastOTPSendTime!).inSeconds;
      if (elapsed < delaySeconds) {
        throw OTPException(
          OTPErrorMessages.getMessageWithContext(
            OTPErrorCode.tooManyRequests,
            timeRemaining: delaySeconds - elapsed,
          ),
          code: OTPErrorCode.tooManyRequests,
          countryCode: _currentCountryCode,
        );
      }
    }
  }

  /// فحص التحديث الزمني لإعادة الإرسال
  void _checkRateLimitForResend({int delaySeconds = 60}) {
    _checkRateLimit(delaySeconds: delaySeconds);
  }

  /// تحويل أكواد أخطاء Firebase
  String _mapFirebaseErrorCode(String firebaseCode) {
    switch (firebaseCode) {
      case 'not-found':
        return OTPErrorCode.sessionNotFound;
      case 'permission-denied':
        return OTPErrorCode.invalidCredentials;
      case 'unauthenticated':
        return OTPErrorCode.unauthenticated;
      case 'deadline-exceeded':
        return OTPErrorCode.timeoutError;
      case 'resource-exhausted':
        return OTPErrorCode.rateLimitExceeded;
      default:
        return OTPErrorCode.providerError;
    }
  }

  /// بدء مراقبة الوقت المتبقي
  void _startTimerMonitoring(int seconds) {
    _stopTimerMonitoring();

    _remainingSeconds = seconds;
    _remainingTimeController.add(_remainingSeconds);

    _statusTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _remainingSeconds--;
      _remainingTimeController.add(_remainingSeconds);

      if (_remainingSeconds <= 0) {
        _stopTimerMonitoring();
      }
    });
  }

  /// إيقاف مراقبة الوقت
  void _stopTimerMonitoring() {
    _statusTimer?.cancel();
    _statusTimer = null;
    _remainingSeconds = 0;
  }

  /// الحصول على البيانات الحالية
  OTPData getCurrentOTPData() {
    return OTPData(
      verified: false,
      remainingSeconds: _remainingSeconds,
      phoneNumber: _currentPhoneNumber,
      countryCode: _currentCountryCode,
      verifyAttempts: _verifyAttempts,
      maxVerifyAttempts: _maxVerifyAttempts,
      exists: _currentPhoneNumber != null,
      sentAt: _lastOTPSendTime,
      expiresAt: _otpExpiresAt,
    );
  }

  /// إعادة تعيين حالة OTP
  void resetOTP() {
    _stopTimerMonitoring();
    _currentCountryCode = null;
    _currentPhoneNumber = null;
    _verifyAttempts = 0;
    _maxVerifyAttempts = 5;
    _lastOTPSendTime = null;
    _otpExpiresAt = null;
  }

  /// تنظيف الموارد
  void dispose() {
    _stopTimerMonitoring();
    _remainingTimeController.close();
    _otpStatusController.close();
  }

  /// ==================== دوال ثابتة للدول ====================

  /// تنسيق رقم الهاتف حسب الدولة
  static String formatPhoneNumber(String phoneNumber, String countryCode) {
    final country = CountriesDatabase.getCountry(countryCode);
    if (country == null) return phoneNumber;
    return country.formatPhoneNumber(phoneNumber);
  }

  /// التحقق من صحة رقم الهاتف
  static bool isValidPhoneNumber(String phoneNumber, String countryCode) {
    final country = CountriesDatabase.getCountry(countryCode);
    if (country == null) return false;
    return country.isValidPhoneNumber(phoneNumber);
  }

  /// إخفاء رقم الهاتف
  static String maskPhoneNumber(String phoneNumber, String countryCode) {
    final country = CountriesDatabase.getCountry(countryCode);
    if (country == null) return phoneNumber;
    return country.maskPhoneNumber(phoneNumber);
  }

  /// الحصول على معلومات الدولة
  static CountryConfig? getCountryInfo(String countryCode) {
    return CountriesDatabase.getCountry(countryCode);
  }

  /// البحث عن الدول
  static List<CountryConfig> searchCountries(String query) {
    return CountriesDatabase.searchCountries(query);
  }

  /// ==================== دوال المستوى والخبرة ====================

  /// تحديث مستوى/خبرة المستخدم (Admin/System)
  static Future<Map<String, dynamic>> updateUserLevelXP(
      Map<String, dynamic> data) async {
    final functions = FirebaseFunctions.instanceFor(region: 'us-central1');
    final callable = functions.httpsCallable('updateUserPointsXP');
    final result = await callable.call(data);
    return Map<String, dynamic>.from(result.data);
  }

  /// ==================== دوال الأدوار والصلاحيات ====================

  /// تعديل صلاحيات المستخدم (Admin/Owner)
  static Future<Map<String, dynamic>> updateUserRole(
      Map<String, dynamic> data) async {
    final functions = FirebaseFunctions.instanceFor(region: 'us-central1');
    final callable = functions.httpsCallable('updateUserRole');
    final result = await callable.call(data);
    return Map<String, dynamic>.from(result.data);
  }
}
