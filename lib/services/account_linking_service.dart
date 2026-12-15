import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// خدمة ربط الحسابات
/// تضمن توحيد الحسابات عبر طرق تسجيل الدخول المختلفة (البريد، الهاتف، Google، Facebook)
class AccountLinkingService {
  static final _firestore = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;
  static final _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');

  /// الحصول على معرف الحساب الموحد بناءً على البيانات المتاحة
  /// يبحث عن حساب موجود بنفس البريد الإلكتروني أو رقم الهاتف
  /// (عبر Cloud Function — قراءة users/account_linking للآخرين مقيّدة بالقواعد)
  static Future<String?> getUnifiedAccountId({
    String? email,
    String? phoneNumber,
    String?
        socialProviderId, // معرف مزود الخدمة الاجتماعية (Google ID, Facebook ID)
  }) async {
    try {
      debugPrint('🔍 AccountLinkingService: البحث عن حساب موحد');
      debugPrint('📧 Email: $email');
      debugPrint('📱 Phone: $phoneNumber');
      debugPrint('🆔 Social Provider ID: $socialProviderId');

      if ((email == null || email.isEmpty) &&
          (phoneNumber == null || phoneNumber.isEmpty) &&
          (socialProviderId == null || socialProviderId.isEmpty)) {
        return null;
      }

      final result = await _functions
          .httpsCallable('findUnifiedAccount')
          .call({
        'email': email,
        'phoneNumber': phoneNumber,
        'providerId': socialProviderId,
      });
      final data = result.data;
      if (data is Map && data['found'] == true && data['primaryUid'] is String) {
        debugPrint('✅ تم العثور على حساب موحد: ${data['primaryUid']}');
        return data['primaryUid'] as String;
      }

      debugPrint('❌ لم يتم العثور على حساب موحد');
      return null;
    } catch (e) {
      debugPrint('❌ خطأ في البحث عن حساب موحد: $e');
      return null;
    }
  }

  /// البحث عن حساب بالبريد الإلكتروني
  static Future<String?> _findAccountByEmail(String email) async {
    try {
      // البحث في مجموعة المستخدمين
      final query = await _firestore
          .collection('users')
          .where('email', isEqualTo: email.toLowerCase().trim())
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        return query.docs.first.id;
      }

      // البحث في مجموعة ربط الحسابات
      final linkingQuery = await _firestore
          .collection('account_linking')
          .where('email', isEqualTo: email.toLowerCase().trim())
          .limit(1)
          .get();

      if (linkingQuery.docs.isNotEmpty) {
        return linkingQuery.docs.first.data()['primaryUid'] as String?;
      }

      return null;
    } catch (e) {
      debugPrint('❌ خطأ في البحث بالبريد الإلكتروني: $e');
      return null;
    }
  }

  /// البحث عن حساب برقم الهاتف
  static Future<String?> _findAccountByPhone(String phoneNumber) async {
    try {
      // تطبيع رقم الهاتف (إزالة المسافات والرموز)
      final normalizedPhone = phoneNumber.replaceAll(RegExp(r'[\s\-\(\)]'), '');

      // البحث في مجموعة المستخدمين
      final query = await _firestore
          .collection('users')
          .where('phoneNumber', isEqualTo: normalizedPhone)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        return query.docs.first.id;
      }

      // البحث في مجموعة ربط الحسابات
      final linkingQuery = await _firestore
          .collection('account_linking')
          .where('phoneNumber', isEqualTo: normalizedPhone)
          .limit(1)
          .get();

      if (linkingQuery.docs.isNotEmpty) {
        return linkingQuery.docs.first.data()['primaryUid'] as String?;
      }

      return null;
    } catch (e) {
      debugPrint('❌ خطأ في البحث برقم الهاتف: $e');
      return null;
    }
  }

  /// البحث عن حساب بمعرف المزود الاجتماعي
  static Future<String?> _findAccountBySocialProvider(String providerId) async {
    try {
      // البحث في مجموعة ربط الحسابات
      final query = await _firestore
          .collection('account_linking')
          .where('providerIds', arrayContains: providerId)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        return query.docs.first.data()['primaryUid'] as String?;
      }

      return null;
    } catch (e) {
      debugPrint('❌ خطأ في البحث بمعرف المزود الاجتماعي: $e');
      return null;
    }
  }

  /// ربط طريقة تسجيل دخول جديدة بحساب موجود
  /// (عبر Cloud Function — كتابة account_linking/users للآخرين مقيّدة)
  static Future<bool> linkAuthProvider({
    required String primaryUid,
    required String providerType, // 'email', 'phone', 'google', 'facebook'
    String? email,
    String? phoneNumber,
    String? providerId,
    Map<String, dynamic>? additionalDetails,
  }) async {
    try {
      debugPrint('🔗 AccountLinkingService: ربط طريقة تسجيل دخول');
      debugPrint('🆔 Primary UID: $primaryUid');
      debugPrint('🔧 Provider Type: $providerType');

      final result = await _functions
          .httpsCallable('linkAuthProviderAccount')
          .call({
        'primaryUid': primaryUid,
        'providerType': providerType,
        'email': email,
        'phoneNumber': phoneNumber,
        'providerId': providerId,
        'providerDetails': additionalDetails,
      });
      final data = result.data;
      final ok = data is Map && data['success'] == true;
      debugPrint(ok ? '✅ تم ربط طريقة تسجيل الدخول بنجاح' : '❌ فشل ربط طريقة الدخول');
      return ok;
    } catch (e) {
      debugPrint('❌ خطأ في ربط طريقة تسجيل الدخول: $e');
      return false;
    }
  }

  /// تحديث بيانات المستخدم الأساسية
  static Future<void> _updateUserPrimaryAccount(
    String uid,
    String providerType,
    String? email,
    String? phoneNumber,
  ) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      Map<String, dynamic> updates = {};

      // تحديث قائمة المزودين في المستخدم
      final userDoc = await userRef.get();
      if (userDoc.exists) {
        final userData = userDoc.data()!;
        final providers = List<String>.from(userData['authProviders'] ?? []);
        if (!providers.contains(providerType)) {
          providers.add(providerType);
          updates['authProviders'] = providers;
        }

        // تحديث البريد الإلكتروني إذا لم يكن موجوداً
        if (email != null &&
            email.isNotEmpty &&
            (userData['email'] == null ||
                userData['email'].toString().isEmpty)) {
          updates['email'] = email.toLowerCase().trim();
        }

        // تحديث رقم الهاتف إذا لم يكن موجوداً
        if (phoneNumber != null &&
            phoneNumber.isNotEmpty &&
            (userData['phoneNumber'] == null ||
                userData['phoneNumber'].toString().isEmpty)) {
          updates['phoneNumber'] =
              phoneNumber.replaceAll(RegExp(r'[\s\-\(\)]'), '');
        }

        // تحديث مزود المصادقة الحالي
        updates['authProvider'] = providerType;
        updates['lastAuthProvider'] = providerType;
        updates['lastAuthAt'] = FieldValue.serverTimestamp();

        if (updates.isNotEmpty) {
          await userRef.update(updates);
        }
      }
    } catch (e) {
      debugPrint('❌ خطأ في تحديث بيانات المستخدم الأساسية: $e');
    }
  }

  /// التحقق من إمكانية ربط الحسابات
  /// يمنع ربط الحسابات إذا كانت هناك تضاربات خطيرة
  static Future<AccountLinkingResult> canLinkAccounts({
    String? email,
    String? phoneNumber,
    String? providerId,
  }) async {
    try {
      debugPrint('🔍 AccountLinkingService: التحقق من إمكانية ربط الحسابات');

      final existingAccountId = await getUnifiedAccountId(
        email: email,
        phoneNumber: phoneNumber,
        socialProviderId: providerId,
      );

      if (existingAccountId != null) {
        // حساب موجود يمكن ربطه
        return AccountLinkingResult(
          canLink: true,
          existingAccountId: existingAccountId,
          requiresMerge: false,
        );
      }

      // التحقق من التضاربات المحتملة
      final conflicts = await _checkForConflicts(email, phoneNumber);

      if (conflicts.hasConflicts) {
        return AccountLinkingResult(
          canLink: false,
          existingAccountId: null,
          requiresMerge: true,
          conflictDetails: conflicts.conflictDetails,
        );
      }

      return AccountLinkingResult(
        canLink: true,
        existingAccountId: null,
        requiresMerge: false,
      );
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من إمكانية ربط الحسابات: $e');
      return AccountLinkingResult(
        canLink: false,
        existingAccountId: null,
        requiresMerge: false,
        error: e.toString(),
      );
    }
  }

  /// التحقق من التضاربات المحتملة
  static Future<AccountConflicts> _checkForConflicts(
    String? email,
    String? phoneNumber,
  ) async {
    final conflicts = AccountConflicts();

    // التحقق من أن البريد الإلكتروني غير مرتبط بحساب مختلف
    if (email != null && email.isNotEmpty) {
      final emailAccount = await _findAccountByEmail(email);
      if (emailAccount != null) {
        conflicts.addConflict('email', 'البريد الإلكتروني مرتبط بحساب آخر');
      }
    }

    // التحقق من أن رقم الهاتف غير مرتبط بحساب مختلف
    if (phoneNumber != null && phoneNumber.isNotEmpty) {
      final phoneAccount = await _findAccountByPhone(phoneNumber);
      if (phoneAccount != null) {
        conflicts.addConflict('phone', 'رقم الهاتف مرتبط بحساب آخر');
      }
    }

    return conflicts;
  }

  /// الحصول على جميع طرق تسجيل الدخول المرتبطة بحساب
  static Future<Map<String, dynamic>?> getLinkedAuthProviders(
      String uid) async {
    try {
      final result = await _functions
          .httpsCallable('getLinkedAuthProvidersAccount')
          .call({'uid': uid});
      final data = result.data;
      if (data is Map && data['data'] is Map) {
        return Map<String, dynamic>.from(data['data'] as Map);
      }
      return null;
    } catch (e) {
      debugPrint('❌ خطأ في الحصول على طرق تسجيل الدخول المرتبطة: $e');
      return null;
    }
  }

  /// الحصول على جميع معلومات الاتصال للمستخدم (للوحة التحكم)
  static Future<Map<String, dynamic>> getAllContactInfo(String uid) async {
    try {
      debugPrint(
          '🔍 AccountLinkingService: الحصول على معلومات الاتصال الكاملة');

      // الحصول على بيانات المستخدم الأساسية
      final userDoc = await _firestore.collection('users').doc(uid).get();
      final userData = userDoc.data() ?? {};

      // الحصول على معلومات ربط الحسابات
      final linkingDoc =
          await _firestore.collection('account_linking').doc(uid).get();
      final linkingData = linkingDoc.data() ?? {};

      // الحصول على جميع الحسابات المرتبطة
      final linkedAccounts = <Map<String, dynamic>>[];

      if (linkingData['providers'] != null) {
        final providers = List<String>.from(linkingData['providers']);

        for (final provider in providers) {
          final providerInfo = <String, dynamic>{
            'provider': provider,
            'displayName': _getProviderDisplayName(provider),
          };

          // إضافة تفاصيل خاصة بكل مزود
          if (provider == 'email' && userData['email'] != null) {
            providerInfo['email'] = userData['email'];
          } else if (provider == 'phone' && userData['phoneNumber'] != null) {
            providerInfo['phoneNumber'] = userData['phoneNumber'];
          } else if (provider == 'google' &&
              linkingData['providerDetails'] != null) {
            final rawDetails = linkingData['providerDetails'];
            final details = rawDetails is Map
                ? Map<String, dynamic>.from(rawDetails)
                : <String, dynamic>{};
            final googleDetails = details['google'];
            providerInfo['details'] = googleDetails is Map
                ? Map<String, dynamic>.from(googleDetails)
                : <String, dynamic>{};
          } else if (provider == 'facebook' &&
              linkingData['providerDetails'] != null) {
            final rawDetails = linkingData['providerDetails'];
            final details = rawDetails is Map
                ? Map<String, dynamic>.from(rawDetails)
                : <String, dynamic>{};
            final facebookDetails = details['facebook'];
            providerInfo['details'] = facebookDetails is Map
                ? Map<String, dynamic>.from(facebookDetails)
                : <String, dynamic>{};
          }

          linkedAccounts.add(providerInfo);
        }
      }

      // الحصول على معلومات الحسابات المرتبطة الأخرى
      if (userData['linkedAccounts'] != null) {
        final linkedUids = List<String>.from(userData['linkedAccounts']);

        for (final linkedUid in linkedUids) {
          if (linkedUid != uid) {
            final linkedUserDoc =
                await _firestore.collection('users').doc(linkedUid).get();
            if (linkedUserDoc.exists) {
              final linkedUserData =
                  Map<String, dynamic>.from(linkedUserDoc.data()!);
              linkedAccounts.add({
                'uid': linkedUid,
                'name': linkedUserData['name'],
                'email': linkedUserData['email'],
                'phoneNumber': linkedUserData['phoneNumber'],
                'authProvider': linkedUserData['authProvider'],
                'isLinked': true,
              });
            }
          }
        }
      }

      final rawProviderDetails = linkingData['providerDetails'];
      final linkedProviders = <String, dynamic>{};
      if (rawProviderDetails is Map) {
        for (final entry in rawProviderDetails.entries) {
          linkedProviders[entry.key.toString()] = entry.value is Map
              ? Map<String, dynamic>.from(entry.value as Map)
              : <String, dynamic>{};
        }
      }

      return {
        'primaryUid': uid,
        'email': userData['email'],
        'phoneNumber': userData['phoneNumber'],
        'name': userData['name'],
        'authProvider': userData['authProvider'],
        'authProviders': userData['authProviders'] ?? [],
        'lastAuthProvider': userData['lastAuthProvider'],
        'lastAuthAt': userData['lastAuthAt'],
        'isPrimaryAccount': userData['isPrimaryAccount'] ?? true,
        'primaryAccountId': userData['primaryAccountId'],
        'linkedAccounts': linkedAccounts,
        'linkedProviders': linkedProviders,
        'providers': linkingData['providers'] ?? [],
        'providerIds': linkingData['providerIds'] ?? [],
      };
    } catch (e) {
      debugPrint('❌ خطأ في الحصول على معلومات الاتصال الكاملة: $e');
      return {
        'primaryUid': uid,
        'error': e.toString(),
      };
    }
  }

  /// الحصول على اسم المزود المعروض
  static String _getProviderDisplayName(String provider) {
    switch (provider) {
      case 'email':
        return 'البريد الإلكتروني';
      case 'phone':
        return 'رقم الهاتف';
      case 'google':
        return 'جوجل';
      case 'facebook':
        return 'فيسبوك';
      case 'apple':
        return 'آبل';
      default:
        return provider;
    }
  }

  /// التحقق من صحة طريقة تسجيل الدخول (منع التسجيل الوهمي)
  static Future<bool> validateAuthProvider({
    required String providerType,
    String? email,
    String? phoneNumber,
    String? providerId,
  }) async {
    try {
      debugPrint('🔍 AccountLinkingService: التحقق من صحة طريقة تسجيل الدخول');

      // التحقق من البريد الإلكتروني
      if (providerType == 'email' && email != null) {
        final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
        if (!emailRegex.hasMatch(email)) {
          debugPrint('❌ البريد الإلكتروني غير صالح');
          return false;
        }

        // التحقق من المجالات المشبوهة
        final suspiciousDomains = [
          'tempmail.com',
          'fake-mail.com',
          '10minutemail.com'
        ];
        final domain = email.split('@').last.toLowerCase();
        if (suspiciousDomains.contains(domain)) {
          debugPrint('❌ مجال مشبوه تم اكتشافه');
          return false;
        }
      }

      // التحقق من رقم الهاتف
      if (providerType == 'phone' && phoneNumber != null) {
        final normalizedPhone =
            phoneNumber.replaceAll(RegExp(r'[\s\-\(\)]'), '');
        if (normalizedPhone.length < 10 || normalizedPhone.length > 15) {
          debugPrint('❌ رقم الهاتف غير صالح');
          return false;
        }
      }

      // التحقق من معرف المزود الاجتماعي
      if ((providerType == 'google' || providerType == 'facebook') &&
          providerId != null) {
        if (providerId.isEmpty || providerId.length < 5) {
          debugPrint('❌ معرف المزود الاجتماعي غير صالح');
          return false;
        }
      }

      debugPrint('✅ طريقة تسجيل الدخول صالحة');
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من صحة طريقة تسجيل الدخول: $e');
      return false;
    }
  }

  /// التحقق من الحسابات الوهمية والمحظورة
  /// (عبر Cloud Function — قراءة blacklist مقيّدة بالقواعد)
  static Future<bool> isFakeAccount({
    String? email,
    String? phoneNumber,
  }) async {
    try {
      debugPrint('🔍 AccountLinkingService: التحقق من الحسابات الوهمية');

      if ((email == null || email.isEmpty) &&
          (phoneNumber == null || phoneNumber.isEmpty)) {
        return false;
      }

      final result = await _functions
          .httpsCallable('findUnifiedAccount')
          .call({'email': email, 'phoneNumber': phoneNumber});
      final data = result.data;
      final isFake = data is Map && data['isFake'] == true;
      debugPrint(isFake ? '❌ الحساب وهمي أو محظور' : '✅ الحساب ليس وهمياً');
      return isFake;
    } catch (e) {
      debugPrint('❌ خطأ في التحقق من الحسابات الوهمية: $e');
      return false;
    }
  }

  /// معالجة تسجيل الدخول وربط الحسابات
  static Future<void> handleSignInAndLinkAccounts({
    String? email,
    String? phoneNumber,
    required String provider,
    required Map<String, dynamic> providerDetails,
  }) async {
    try {
      debugPrint('🔗 AccountLinkingService: معالجة تسجيل الدخول وربط الحسابات');
      debugPrint('🔧 Provider: $provider');
      debugPrint('📧 Email: $email');
      debugPrint('📱 Phone: $phoneNumber');

      final currentUser = _auth.currentUser;
      if (currentUser == null) {
        debugPrint('❌ لا يوجد مستخدم مسجل دخول حالياً');
        return;
      }

      // التحقق من صحة طريقة المصادقة
      final isValid = await validateAuthProvider(
        providerType: provider,
        email: email,
        phoneNumber: phoneNumber,
        providerId: providerDetails['providerId'],
      );

      if (!isValid) {
        debugPrint('❌ طريقة المصادقة غير صالحة');
        return;
      }

      // التحقق من الحسابات الوهمية
      final isFake = await isFakeAccount(
        email: email,
        phoneNumber: phoneNumber,
      );

      if (isFake) {
        debugPrint('❌ الحساب وهمي أو محظور');
        return;
      }

      // البحث عن حساب موحد
      final existingAccountId = await getUnifiedAccountId(
        email: email,
        phoneNumber: phoneNumber,
        socialProviderId: providerDetails['providerId'],
      );

      if (existingAccountId != null && existingAccountId != currentUser.uid) {
        debugPrint('🔗 تم العثور على حساب موحد: $existingAccountId');

        // ربط المستخدم الحالي بالحساب الموحد
        await linkAuthProvider(
          primaryUid: existingAccountId,
          providerType: provider,
          email: email,
          phoneNumber: phoneNumber,
          providerId: providerDetails['providerId'],
          additionalDetails: providerDetails,
        );

        // تحديث المستخدم الحالي للإشارة إلى الحساب الأساسي
        await _firestore.collection('users').doc(currentUser.uid).update({
          'primaryAccountId': existingAccountId,
          'isPrimaryAccount': false,
        });

        debugPrint('✅ تم ربط الحساب بنجاح');
      } else {
        debugPrint('✅ لا يوجد حساب موحد، ربط بالمستخدم الحالي');

        // ربط طريقة المصادقة بالمستخدم الحالي
        await linkAuthProvider(
          primaryUid: currentUser.uid,
          providerType: provider,
          email: email,
          phoneNumber: phoneNumber,
          providerId: providerDetails['providerId'],
          additionalDetails: providerDetails,
        );
      }
    } catch (e) {
      debugPrint('❌ خطأ في معالجة تسجيل الدخول وربط الحسابات: $e');
    }
  }
}

/// نتيجة التحقق من إمكانية ربط الحسابات
class AccountLinkingResult {
  final bool canLink;
  final String? existingAccountId;
  final bool requiresMerge;
  final Map<String, dynamic>? conflictDetails;
  final String? error;

  AccountLinkingResult({
    required this.canLink,
    this.existingAccountId,
    required this.requiresMerge,
    this.conflictDetails,
    this.error,
  });
}

/// معلومات التضاربات في الحسابات
class AccountConflicts {
  final Map<String, String> _conflicts = {};

  bool get hasConflicts => _conflicts.isNotEmpty;
  Map<String, dynamic> get conflictDetails => Map.from(_conflicts);

  void addConflict(String type, String message) {
    _conflicts[type] = message;
  }
}
