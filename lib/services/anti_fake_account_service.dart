import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// خدمة منع التسجيل الوهمي
/// تحلل الأنماط المشبوهة وتمنع إنشاء حسابات وهمية
class AntiFakeAccountService {
  static final _firestore = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  /// المجالات المشبوهة للبريد الإلكتروني
  static const List<String> suspiciousEmailDomains = [
    'tempmail.com',
    'fake-mail.com',
    '10minutemail.com',
    'guerrillamail.com',
    'mailinator.com',
    'trashmail.com',
    'yopmail.com',
    'getairmail.com',
    'sharklasers.com',
    'throwawaymail.com',
  ];

  /// أنماط الأسماء المشبوهة
  static const List<String> suspiciousNamePatterns = [
    r'^[a-z]+[0-9]+$',  // مثل "user123"
    r'^test.*$',         // يبدأ بـ "test"
    r'^fake.*$',         // يبدأ بـ "fake"
    r'^dummy.*$',        // يبدأ بـ "dummy"
  ];

  /// الحد الأقصى للحسابات من نفس الجهاز في فترة زمنية قصيرة
  static const int maxAccountsPerDevice = 3;
  static const int maxAccountsPerHour = 5;

  /// التحقق من أن الحساب ليس وهمياً
  static Future<AccountValidationResult> validateAccount({
    required String email,
    String? phoneNumber,
    String? name,
  }) async {
    try {
      debugPrint('🔍 AntiFakeAccountService: التحقق من صحة الحساب');
      
      final issues = <AccountIssue>[];
      final score = _calculateTrustScore(email: email, phoneNumber: phoneNumber, name: name);

      // التحقق من البريد الإلكتروني
      final emailValidation = _validateEmail(email);
      if (!emailValidation.isValid) {
        issues.addAll(emailValidation.issues);
      }

      // التحقق من رقم الهاتف
      if (phoneNumber != null) {
        final phoneValidation = _validatePhoneNumber(phoneNumber);
        if (!phoneValidation.isValid) {
          issues.addAll(phoneValidation.issues);
        }
      }

      // التحقق من الاسم
      if (name != null) {
        final nameValidation = _validateName(name);
        if (!nameValidation.isValid) {
          issues.addAll(nameValidation.issues);
        }
      }

      // التحقق من القيود الزمنية
      final timeValidation = await _validateTimeConstraints();
      if (!timeValidation.isValid) {
        issues.addAll(timeValidation.issues);
      }

      // التحقق من التكرار
      final duplicateValidation = await _checkForDuplicates(email, phoneNumber);
      if (!duplicateValidation.isValid) {
        issues.addAll(duplicateValidation.issues);
      }

      // التحقق من الأجهزة
      final deviceValidation = await _validateDevice();
      if (!deviceValidation.isValid) {
        issues.addAll(deviceValidation.issues);
      }

      final isValid = score >= 50 && issues.isEmpty;

      debugPrint('📊 نتيجة التحقق: ${isValid ? "صالح" : "مشبوه"}');
      debugPrint('📈 درجة الثقة: $score');
      debugPrint('⚠️ عدد المشاكل: ${issues.length}');

      if (!isValid) {
        // تسجيل الحساب المشبوه
        await _logSuspiciousAccount(email, phoneNumber, name, issues, score);
      }

      return AccountValidationResult(
        isValid: isValid,
        trustScore: score,
        issues: issues,
        requiresManualReview: score < 30 || issues.length > 2,
      );
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من صحة الحساب: $e');
      return AccountValidationResult(
        isValid: false,
        trustScore: 0,
        issues: [AccountIssue(
          type: 'system_error',
          message: 'خطأ في النظام',
          severity: 'high',
        )],
        requiresManualReview: true,
      );
    }
  }

  /// حساب درجة الثقة للحساب
  static int _calculateTrustScore({
    required String email,
    String? phoneNumber,
    String? name,
  }) {
    int score = 100;

    // تقليل الدرجة للمجالات المشبوهة
    final domain = email.split('@').last.toLowerCase();
    if (suspiciousEmailDomains.contains(domain)) {
      score -= 40;
    }

    // تقليل الدرجة للأسماء المشبوهة
    if (name != null) {
      for (final pattern in suspiciousNamePatterns) {
        if (RegExp(pattern).hasMatch(name.toLowerCase())) {
          score -= 20;
          break;
        }
      }
    }

    // زيادة الدرجة لوجود رقم هاتف حقيقي
    if (phoneNumber != null && phoneNumber.length >= 10) {
      score += 10;
    }

    // زيادة الدرجة للبريد الإلكتروني الحقيقي
    if (!suspiciousEmailDomains.contains(domain)) {
      score += 10;
    }

    return score.clamp(0, 100);
  }

  /// التحقق من البريد الإلكتروني
  static ValidationResult _validateEmail(String email) {
    final issues = <AccountIssue>[];

    // التحقق من الصيغة
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(email)) {
      issues.add(AccountIssue(
        type: 'invalid_email_format',
        message: 'صيغة البريد الإلكتروني غير صالحة',
        severity: 'high',
      ));
    }

    // التحقق من المجالات المشبوهة
    final domain = email.split('@').last.toLowerCase();
    if (suspiciousEmailDomains.contains(domain)) {
      issues.add(AccountIssue(
        type: 'suspicious_email_domain',
        message: 'مجال بريد إلكتروني مشبوه',
        severity: 'high',
      ));
    }

    return ValidationResult(
      isValid: issues.isEmpty,
      issues: issues,
    );
  }

  /// التحقق من رقم الهاتف
  static ValidationResult _validatePhoneNumber(String phoneNumber) {
    final issues = <AccountIssue>[];

    // تطبيع رقم الهاتف
    final normalizedPhone = phoneNumber.replaceAll(RegExp(r'[\s\-\(\)]'), '');

    // التحقق من الطول
    if (normalizedPhone.length < 10 || normalizedPhone.length > 15) {
      issues.add(AccountIssue(
        type: 'invalid_phone_length',
        message: 'رقم الهاتف غير صالح',
        severity: 'high',
      ));
    }

    // التحقق من الأرقام المتكررة
    if (RegExp(r'^(\d)\1+$').hasMatch(normalizedPhone)) {
      issues.add(AccountIssue(
        type: 'repeated_phone_digits',
        message: 'رقم هاتف مشبوه',
        severity: 'medium',
      ));
    }

    return ValidationResult(
      isValid: issues.isEmpty,
      issues: issues,
    );
  }

  /// التحقق من الاسم
  static ValidationResult _validateName(String name) {
    final issues = <AccountIssue>[];

    // التحقق من الأنماط المشبوهة
    for (final pattern in suspiciousNamePatterns) {
      if (RegExp(pattern).hasMatch(name.toLowerCase())) {
        issues.add(AccountIssue(
          type: 'suspicious_name_pattern',
          message: 'اسم مشبوه',
          severity: 'medium',
        ));
        break;
      }
    }

    // التحقق من الطول
    if (name.length < 2 || name.length > 50) {
      issues.add(AccountIssue(
        type: 'invalid_name_length',
        message: 'طول الاسم غير صالح',
        severity: 'low',
      ));
    }

    return ValidationResult(
      isValid: issues.isEmpty,
      issues: issues,
    );
  }

  /// التحقق من القيود الزمنية
  static Future<ValidationResult> _validateTimeConstraints() async {
    final issues = <AccountIssue>[];

    try {
      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        return ValidationResult(isValid: true, issues: []);
      }

      // التحقق من عدد الحسابات المنشأة في الساعة الأخيرة
      final oneHourAgo = DateTime.now().subtract(const Duration(hours: 1));
      final recentAccountsQuery = await _firestore
          .collection('users')
          .where('createdAt', isGreaterThanOrEqualTo: oneHourAgo)
          .get();

      if (recentAccountsQuery.docs.length >= maxAccountsPerHour) {
        issues.add(AccountIssue(
          type: 'too_many_recent_accounts',
          message: 'تم تجاوز الحد المسموح من الحسابات',
          severity: 'high',
        ));
      }
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من القيود الزمنية: $e');
    }

    return ValidationResult(
      isValid: issues.isEmpty,
      issues: issues,
    );
  }

  /// التحقق من التكرار
  static Future<ValidationResult> _checkForDuplicates(
    String email,
    String? phoneNumber,
  ) async {
    final issues = <AccountIssue>[];

    try {
      // التحقق من تكرار البريد الإلكتروني
      final emailQuery = await _firestore
          .collection('users')
          .where('email', isEqualTo: email.toLowerCase().trim())
          .limit(1)
          .get();

      if (emailQuery.docs.isNotEmpty) {
        issues.add(AccountIssue(
          type: 'duplicate_email',
          message: 'البريد الإلكتروني مسجل مسبقاً',
          severity: 'high',
        ));
      }

      // التحقق من تكرار رقم الهاتف
      if (phoneNumber != null) {
        final normalizedPhone = phoneNumber.replaceAll(RegExp(r'[\s\-\(\)]'), '');
        final phoneQuery = await _firestore
            .collection('users')
            .where('phoneNumber', isEqualTo: normalizedPhone)
            .limit(1)
            .get();

        if (phoneQuery.docs.isNotEmpty) {
          issues.add(AccountIssue(
            type: 'duplicate_phone',
            message: 'رقم الهاتف مسجل مسبقاً',
            severity: 'high',
          ));
        }
      }
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من التكرار: $e');
    }

    return ValidationResult(
      isValid: issues.isEmpty,
      issues: issues,
    );
  }

  /// التحقق من الأجهزة
  static Future<ValidationResult> _validateDevice() async {
    final issues = <AccountIssue>[];

    try {
      final deviceInfo = DeviceInfoPlugin();
      String deviceId = 'unknown';

      // الحصول على معرف الجهاز
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidInfo = await deviceInfo.androidInfo;
        deviceId = androidInfo.id;
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosInfo = await deviceInfo.iosInfo;
        deviceId = iosInfo.identifierForVendor ?? 'unknown';
      }

      // التحقق من عدد الحسابات من نفس الجهاز
      final deviceQuery = await _firestore
          .collection('users')
          .where('deviceId', isEqualTo: deviceId)
          .limit(maxAccountsPerDevice + 1)
          .get();

      if (deviceQuery.docs.length >= maxAccountsPerDevice) {
        issues.add(AccountIssue(
          type: 'too_many_accounts_on_device',
          message: 'تم تجاوز الحد المسموح من الحسابات على هذا الجهاز',
          severity: 'high',
        ));
      }
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من الأجهزة: $e');
    }

    return ValidationResult(
      isValid: issues.isEmpty,
      issues: issues,
    );
  }

  /// تسجيل الحساب المشبوه
  static Future<void> _logSuspiciousAccount(
    String email,
    String? phoneNumber,
    String? name,
    List<AccountIssue> issues,
    int trustScore,
  ) async {
    try {
      await _firestore.collection('suspicious_accounts').add({
        'email': email.toLowerCase().trim(),
        'phoneNumber': phoneNumber?.replaceAll(RegExp(r'[\s\-\(\)]'), ''),
        'name': name,
        'issues': issues.map((issue) => issue.toMap()).toList(),
        'trustScore': trustScore,
        'timestamp': FieldValue.serverTimestamp(),
        'requiresManualReview': trustScore < 30 || issues.length > 2,
      });

      debugPrint('⚠️ تم تسجيل حساب مشبوه');
    } catch (e) {
      debugPrint('❌ خطأ في تسجيل الحساب المشبوه: $e');
    }
  }

  /// إضافة بريد إلكتروني إلى القائمة السوداء
  static Future<bool> addToBlacklist({
    required String email,
    String? phoneNumber,
    String? reason,
  }) async {
    try {
      final blacklistData = {
        'email': email.toLowerCase().trim(),
        'phoneNumber': phoneNumber?.replaceAll(RegExp(r'[\s\-\(\)]'), ''),
        'reason': reason ?? 'Added by admin',
        'timestamp': FieldValue.serverTimestamp(),
      };

      await _firestore.collection('blacklist').add(blacklistData);
      debugPrint('✅ تمت إضافة البريد الإلكتروني إلى القائمة السوداء');
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في إضافة البريد الإلكتروني إلى القائمة السوداء: $e');
      return false;
    }
  }

  /// إزالة بريد إلكتروني من القائمة السوداء
  static Future<bool> removeFromBlacklist(String email) async {
    try {
      final query = await _firestore
          .collection('blacklist')
          .where('email', isEqualTo: email.toLowerCase().trim())
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        await query.docs.first.reference.delete();
        debugPrint('✅ تمت إزالة البريد الإلكتروني من القائمة السوداء');
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('❌ خطأ في إزالة البريد الإلكتروني من القائمة السوداء: $e');
      return false;
    }
  }
}

/// نتيجة التحقق من الحساب
class AccountValidationResult {
  final bool isValid;
  final int trustScore;
  final List<AccountIssue> issues;
  final bool requiresManualReview;

  AccountValidationResult({
    required this.isValid,
    required this.trustScore,
    required this.issues,
    required this.requiresManualReview,
  });
}

/// نتيجة التحقق
class ValidationResult {
  final bool isValid;
  final List<AccountIssue> issues;

  ValidationResult({
    required this.isValid,
    required this.issues,
  });
}

/// مشكلة في الحساب
class AccountIssue {
  final String type;
  final String message;
  final String severity; // 'low', 'medium', 'high'

  AccountIssue({
    required this.type,
    required this.message,
    required this.severity,
  });

  Map<String, dynamic> toMap() {
    return {
      'type': type,
      'message': message,
      'severity': severity,
    };
  }
}