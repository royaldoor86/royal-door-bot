import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'dart:math';
import '../core/royal_id_key.dart';
import 'account_linking_service.dart';
import 'ad_manager.dart';

class UserBootstrapService {
  static final _firestore = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  static Future<void> bootstrapUser() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final uid = user.uid;
    debugPrint('🚀 UserBootstrapService: Starting bootstrap for $uid');

    try {
      await Future.wait([
        _createUserIfNotExists(uid, user.displayName, user.email),
        _createWalletIfNotExists(uid),
        _createSettingsIfNotExists(uid),
        _createFollowersIfNotExists(uid),
        _createFollowsIfNotExists(uid),
        _recordCurrentSession(uid),
      ]);
      debugPrint('✅ UserBootstrapService: Bootstrap completed for $uid');

      // إعادة تهيئة AdManager للمستخدم الجديد
      // الآن الإعلانات تعمل على الويب والموبايل
      AdManager().init();
    } catch (e) {
      debugPrint('❌ UserBootstrapService: Bootstrap failed for $uid - $e');
    }
  }

  static Future<void> _recordCurrentSession(String uid) async {
    final deviceInfo = DeviceInfoPlugin();
    String deviceName = "Unknown Device";
    String deviceType = "web";

    if (kIsWeb) {
      final webInfo = await deviceInfo.webBrowserInfo;
      deviceName = webInfo.browserName.name;
      deviceType = "web";
    } else {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidInfo = await deviceInfo.androidInfo;
        deviceName = "${androidInfo.manufacturer} ${androidInfo.model}";
        deviceType = "android";
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosInfo = await deviceInfo.iosInfo;
        deviceName = iosInfo.name;
        deviceType = "ios";
      }
    }

    // استخدام الـ UID كمعرف للجلسة الحالية لضمان تحديثها بدلاً من التكرار اللانهائي
    // أو يمكن استخدام موديل الجهاز + نظام التشغيل كمفتاح فريد
    final sessionId = "${deviceType}_${deviceName.replaceAll(' ', '_')}";

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(sessionId)
        .set({
      'deviceName': deviceName,
      'deviceType': deviceType,
      'lastActive': FieldValue.serverTimestamp(),
      'location': 'الشرق الأوسط', // قيمة افتراضية أو يمكن جلبها بالـ IP لاحقاً
    }, SetOptions(merge: true));
  }

  static Future<void> _createUserIfNotExists(
      String uid, String? name, String? email) async {
    final ref = _firestore.collection('users').doc(uid);
    final doc = await ref.get();

    // الحصول على معلومات المستخدم الحالي من Firebase Auth
    final authUser = _auth.currentUser;
    String? phoneNumber;
    String? providerId;
    String? providerType;

    // استخراج معلومات المزود من Firebase Auth
    if (authUser != null) {
      // الحصول على رقم الهاتف إذا كان متوفراً
      phoneNumber = authUser.phoneNumber;

      // الحصول على معلومات المزود
      for (final providerData in authUser.providerData) {
        if (providerData.providerId == 'phone') {
          phoneNumber = providerData.phoneNumber;
          providerType = 'phone';
        } else if (providerData.providerId == 'google.com') {
          providerId = providerData.uid;
          providerType = 'google';
        } else if (providerData.providerId == 'facebook.com') {
          providerId = providerData.uid;
          providerType = 'facebook';
        } else if (providerData.providerId == 'password') {
          providerType = 'email';
        }
      }
    }

    // التحقق من وجود حساب موحد قبل إنشاء حساب جديد
    final existingAccountId = await AccountLinkingService.getUnifiedAccountId(
      email: email,
      phoneNumber: phoneNumber,
      socialProviderId: providerId,
    );

    if (!doc.exists) {
      if (existingAccountId != null && existingAccountId != uid) {
        // وجدنا حساباً موحداً موجوداً، يجب ربط المستخدم الجديد به
        debugPrint('🔗 UserBootstrapService: ربط المستخدم الجديد بالحساب الموحد $existingAccountId');
        
        // تحديث المستخدم الحالي للإشارة إلى الحساب الأساسي
        await ref.set({
          'uid': uid,
          'primaryAccountId': existingAccountId,
          'isPrimaryAccount': false,
          'name': name ?? 'مستخدم ملكي',
          'email': email ?? '',
          'phoneNumber': phoneNumber ?? '',
          'authProvider': providerType,
          'authProviders': [providerType],
          'lastAuthProvider': providerType,
          'lastAuthAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'isActive': true,
        }, SetOptions(merge: true));

        // ربط طريقة المصادقة بالحساب الأساسي
        await AccountLinkingService.linkAuthProvider(
          primaryUid: existingAccountId,
          providerType: providerType ?? 'unknown',
          email: email,
          phoneNumber: phoneNumber,
          providerId: providerId,
        );

        debugPrint('✅ تم ربط المستخدم الجديد بالحساب الموحد بنجاح');
      } else {
        // إنشاء مستخدم جديد كلياً
        final randomRoyalId = (10000000 + Random().nextInt(90000000)).toString();
        final ridKey = royalIdKey(randomRoyalId);

        await ref.set({
          'uid': uid,
          'royalId': randomRoyalId,
          'shortId': randomRoyalId, // مزامنة الحقلين منذ البداية
          'royalIdKey': ridKey,
          'shortIdKey': ridKey,
          'name': name ?? 'مستخدم ملكي جديد',
          'email': email ?? '',
          'phoneNumber': phoneNumber ?? '',
          'profilePic': authUser?.photoURL, // إضافة صورة البروفايل من Google
          'createdAt': FieldValue.serverTimestamp(),
          'isActive': true,
          'points': 0,
          'stars': 0,
          'userLevel': 1,
          'accountLevel': 1,
          'royalXP': 0,
          'friends': [],
          'following': [],
          'followers': [],
          'authProvider': providerType,
          'authProviders': providerType != null ? [providerType] : [],
          'lastAuthProvider': providerType,
          'lastAuthAt': FieldValue.serverTimestamp(),
          'isPrimaryAccount': true,
          'agentData': {
            'friendlyCoins': 0,
            'invitedCount': 0,
            'referralEarnings': 0,
          }
        }, SetOptions(merge: true));

        // إنشاء سجل ربط الحسابات للحساب الجديد
        if (providerType != null) {
          await AccountLinkingService.linkAuthProvider(
            primaryUid: uid,
            providerType: providerType,
            email: email,
            phoneNumber: phoneNumber,
            providerId: providerId,
          );
        }
      }
    } else {
      // تحديث البيانات المفقودة فقط للمستخدمين الحاليين لضمان عدم تغير الـ ID
      final data = doc.data() ?? {};
      Map<String, dynamic> updates = {};

      // لا نقوم بتغيير الـ ID إذا كان موجوداً (للحفاظ على الأرقام المميزة)
      // نقوم فقط بتوليده إذا كان مفقوداً تماماً
      if (data['royalId'] == null || data['royalId'].toString().isEmpty) {
        final randomRoyalId = (10000000 + Random().nextInt(90000000)).toString();
        updates['royalId'] = randomRoyalId;
        updates['royalIdKey'] = royalIdKey(randomRoyalId);
        if (data['shortId'] == null) {
          updates['shortId'] = randomRoyalId;
          updates['shortIdKey'] = royalIdKey(randomRoyalId);
        }
      }
      // مزامنة المفاتيح المطبّعة للوثائق القديمة
      if (data['royalId'] != null && data['royalIdKey'] == null) {
        updates['royalIdKey'] = royalIdKey(data['royalId']);
      }
      if (data['shortId'] != null && data['shortIdKey'] == null) {
        updates['shortIdKey'] = royalIdKey(data['shortId']);
      }

      if (data['agentData'] == null) {
        updates['agentData'] = {
          'friendlyCoins': 0,
          'invitedCount': 0,
          'referralEarnings': 0,
        };
      }

      // إضافة تاريخ الانضمام إذا لم يكن موجوداً
      if (data['createdAt'] == null && data['joinDate'] == null) {
        if (authUser?.metadata.creationTime != null) {
          updates['createdAt'] =
              Timestamp.fromDate(authUser!.metadata.creationTime!);
          updates['joinDate'] =
              Timestamp.fromDate(authUser.metadata.creationTime!);
        } else {
          updates['createdAt'] = FieldValue.serverTimestamp();
          updates['joinDate'] = FieldValue.serverTimestamp();
        }
      }

      // تحديث معلومات المصادقة
      if (providerType != null) {
        final providers = List<String>.from(data['authProviders'] ?? []);
        if (!providers.contains(providerType)) {
          providers.add(providerType);
          updates['authProviders'] = providers;
        }
        updates['authProvider'] = providerType;
        updates['lastAuthProvider'] = providerType;
        updates['lastAuthAt'] = FieldValue.serverTimestamp();
      }

      // تحديث البريد الإلكتروني ورقم الهاتف إذا لم يكن موجوداً
      if (email != null &&
          email.isNotEmpty &&
          (data['email'] == null ||
              data['email'].toString().trim().isEmpty ||
              data['email'] == 'غير متوفر')) {
        updates['email'] = email;
      }
      if (phoneNumber != null && phoneNumber.isNotEmpty && (data['phoneNumber'] == null || data['phoneNumber'].toString().isEmpty)) {
        updates['phoneNumber'] = phoneNumber;
      }

      // مزامنة بيانات Google الموثوقة مع وثيقة المستخدم الموجودة.
      if (providerType == 'google') {
        updates['uid'] = uid;
        if (name != null &&
            name.isNotEmpty &&
            (data['name'] == null ||
                data['name'].toString().trim().isEmpty ||
                data['name'] == 'غير متوفر' ||
                data['name'] == 'مستخدم' ||
                data['name'] == 'مستخدم ملكي جديد')) {
          updates['name'] = name;
        }
        if (email != null && email.isNotEmpty) {
          updates['email'] = email;
        }
        // إضافة صورة البروفايل من Google
        final photoURL = authUser?.photoURL;
        if (photoURL != null &&
            photoURL.isNotEmpty &&
            (data['profilePic'] == null ||
                data['profilePic'].toString().trim().isEmpty)) {
          updates['profilePic'] = photoURL;
        }
      }

      if (updates.isNotEmpty) {
        await ref.update(updates);
      }

      // ربط طريقة المصادقة إذا لم تكن مرتبطة
      if (providerType != null) {
        await AccountLinkingService.linkAuthProvider(
          primaryUid: uid,
          providerType: providerType,
          email: email,
          phoneNumber: phoneNumber,
          providerId: providerId,
        );
      }
    }
  }

  static Future<void> _createWalletIfNotExists(String uid) async {
    final ref = _firestore.collection('wallets').doc(uid);
    final doc = await ref.get();
    if (!doc.exists) {
      await ref.set({
        'uid': uid,
        'balance': 0,
        'stars': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  static Future<void> _createSettingsIfNotExists(String uid) async {
    final ref = _firestore.collection('settings').doc(uid);
    final doc = await ref.get();
    if (!doc.exists) {
      await ref.set({
        'uid': uid,
        'language': 'ar',
        'notifications': true,
        'theme': 'dark',
      });
    }
  }

  static Future<void> _createFollowersIfNotExists(String uid) async {
    final ref = _firestore.collection('followers').doc(uid);
    final doc = await ref.get();
    if (!doc.exists) await ref.set({'uid': uid, 'count': 0});
  }

  static Future<void> _createFollowsIfNotExists(String uid) async {
    final ref = _firestore.collection('follows').doc(uid);
    final doc = await ref.get();
    if (!doc.exists) await ref.set({'uid': uid, 'count': 0});
  }
}
