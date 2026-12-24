import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/rewards_models.dart';
import '../constants/rewards_constants.dart';
import 'notifications_service.dart';
import 'audit_log_service.dart';

/// خدمة إدارة نظام المكافآت المحسن بالأمان
class RewardsService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  final AuditLogService _auditService = AuditLogService();

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value.replaceAll('%', '')) ?? 0.0;
    }
    return 0.0;
  }

  String? get currentUserUid => _auth.currentUser?.uid;

  /// جلب إعدادات المكافآت من Firestore
  Future<Map<String, dynamic>> getRewardsSettings() async {
    try {
      final docs = await Future.wait([
        _firestore
            .collection(RewardsConstants.collectionSettings)
            .doc(RewardsConstants.collectionConfig)
            .get(),
        _firestore.collection('system_settings').doc('global').get(),
      ]);
      final rewardSettings = docs[0].data() ?? <String, dynamic>{};
      final systemSettings = docs[1].data() ?? <String, dynamic>{};
      return {
        ...rewardSettings,
        RewardsConstants.configIsMaintenance:
            rewardSettings[RewardsConstants.configIsMaintenance] == true ||
                systemSettings['isMaintenanceMode'] == true,
      };
    } catch (e) {
      debugPrint('Error fetching rewards settings: $e');
    }
    // إعدادات افتراضية في حال فشل الجلب أو عدم وجود الوثيقة
    return {
      RewardsConstants.configIsMaintenance: false,
    };
  }

  /// جلب الحزم المتاحة
  Future<List<RewardPackage>> getAvailablePackages() async {
    try {
      final snapshot = await _firestore
          .collection(RewardsConstants.collectionLoyaltyPackages)
          .where('isActive', isEqualTo: true)
          .orderBy('sortOrder')
          .get();

      return snapshot.docs
          .map((doc) => RewardPackage.fromMap(doc.data(), doc.id))
          .toList();
    } catch (e) {
      debugPrint('Error fetching reward packages: $e');
      return [];
    }
  }

  /// جلب حزمة معينة بواسطة معرفها
  Future<RewardPackage?> getPackageById(String packageId) async {
    try {
      final doc = await _firestore
          .collection(RewardsConstants.collectionLoyaltyPackages)
          .doc(packageId)
          .get();
      if (doc.exists) {
        return RewardPackage.fromMap(doc.data()!, doc.id);
      }
    } catch (e) {
      debugPrint('Error fetching package $packageId: $e');
    }
    return null;
  }

  /// الحصول على المكافآت النشطة للمستخدم
  Stream<List<ActiveReward>> getActiveRewards(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection(RewardsConstants.collectionActiveRewards)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ActiveReward.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// الحصول على المكافآت المكتملة للمستخدم
  Stream<List<CompletedReward>> getCompletedRewards(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection(RewardsConstants.collectionCompletedRewards)
        .snapshots()
        .map((snapshot) {
      final rewards = snapshot.docs
          .map((doc) => CompletedReward.fromMap(doc.data(), doc.id))
          .toList();

      // Sort in-memory
      rewards.sort((a, b) => b.completedAt.compareTo(a.completedAt));
      return rewards;
    });
  }

  /// التحقق من قيود معدل الطلبات (Rate Limiting)
  Future<void> _checkRateLimit(String userId, String action) async {
    final now = DateTime.now();
    final windowStart = now.subtract(RewardsConstants.rateLimitWindow);
    final dayStart = DateTime(now.year, now.month, now.day);

    final limitDoc = await _firestore
        .collection(RewardsConstants.collectionRateLimits)
        .doc('${userId}_$action')
        .get();

    if (limitDoc.exists) {
      final data = limitDoc.data()!;
      final List<dynamic> timestamps = data['timestamps'] ?? [];
      final List<DateTime> dates =
          timestamps.map((t) => (t as Timestamp).toDate()).toList();

      // 1. فحص الحد اليومي (Max 10 per day)
      final dailyRequests = dates.where((t) => t.isAfter(dayStart)).length;
      if (dailyRequests >= RewardsConstants.maxDailyRequests) {
        throw RewardsException(
            'لقد تجاوزت الحد الأقصى للطلبات اليومية (10 طلبات).');
      }

      // 2. فحص نافذة الساعة (Max 5 per hour)
      final recentRequests =
          dates.where((t) => t.isAfter(windowStart)).toList();
      if (recentRequests.length >= RewardsConstants.rateLimitMaxRequests) {
        throw RewardsException(RewardsConstants.errorRateLimitExceeded);
      }

      // 3. فحص الطلبات المتكررة بسرعة (Anti-spam)
      if (recentRequests.length >= 2) {
        final lastRequest = recentRequests[recentRequests.length - 2];
        final timeSinceLast = now.difference(lastRequest).inSeconds;
        if (timeSinceLast < 2) {
          throw RewardsException('يرجى الانتظار قبل إجراء طلب آخر.');
        }
      }

      // تحديث القائمة
      dates.add(now);
      await limitDoc.reference.set({
        'timestamps': dates.map((t) => Timestamp.fromDate(t)).toList(),
        'lastUpdate': FieldValue.serverTimestamp(),
      });
    } else {
      await _firestore
          .collection(RewardsConstants.collectionRateLimits)
          .doc('${userId}_$action')
          .set({
        'timestamps': [Timestamp.fromDate(now)],
        'lastUpdate': FieldValue.serverTimestamp(),
      });
    }
  }

  /// التحقق من السلوك المشبوه (Anti-Cheat Detection)
  Future<void> _checkSuspiciousActivity(String userId, String action) async {
    final now = DateTime.now();

    // جلب سجل الأنشطة المشبوهة
    final suspiciousDoc =
        await _firestore.collection('anti_cheat_logs').doc(userId).get();

    if (suspiciousDoc.exists) {
      final data = suspiciousDoc.data()!;
      final int flagCount = data['flagCount'] ?? 0;
      final DateTime? lastFlagTime =
          (data['lastFlagTime'] as Timestamp?)?.toDate();

      // إذا كان المستخدم لديه الكثير من الأعلام، حظره مؤقتاً
      if (flagCount >= 10) {
        throw RewardsException(
            'تم تعليق حسابك مؤقتاً بسبب نشاط مشبوه. يرجى التواصل مع الدعم.');
      }

      // فحص التكرار السريع للأنشطة
      if (lastFlagTime != null) {
        final timeSinceLastFlag = now.difference(lastFlagTime).inMinutes;
        if (timeSinceLastFlag < 5) {
          // زيادة عدد الأعلام
          await suspiciousDoc.reference.update({
            'flagCount': flagCount + 1,
            'lastFlagTime': FieldValue.serverTimestamp(),
            'flags': FieldValue.arrayUnion([
              {
                'action': action,
                'timestamp': FieldValue.serverTimestamp(),
                'reason': 'rapid_activity',
              }
            ]),
          });

          if (flagCount + 1 >= 5) {
            throw RewardsException(
                'تم رصد نشاط غير طبيعي. يرجى الانتظار قليلاً.');
          }
        }
      }
    } else {
      // إنشاء سجل جديد
      await _firestore.collection('anti_cheat_logs').doc(userId).set({
        'flagCount': 0,
        'lastFlagTime': null,
        'flags': [],
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// تسجيل النشاط للأغراض الأمنية
  Future<void> _logSecurityEvent(
      String userId, String action, Map<String, dynamic> details) async {
    await _firestore.collection('security_logs').add({
      'userId': userId,
      'action': action,
      'details': details,
      'timestamp': FieldValue.serverTimestamp(),
      'ipAddress': details['ipAddress'] ?? 'unknown',
      'userAgent': details['userAgent'] ?? 'unknown',
    });
  }

  /// التحقق من حالة الصيانة (Maintenance Mode)
  Future<void> _checkMaintenance() async {
    final settings = await getRewardsSettings();
    final bool isMaintenance =
        settings[RewardsConstants.configIsMaintenance] ?? false;

    if (isMaintenance) {
      throw RewardsException(
          'النظام في وضع الصيانة حالياً. يرجى المحاولة لاحقاً.');
    }
  }

  /// شراء مكافأة جديدة مع خصم الرصيد
  Future<ActiveReward> purchaseReward({
    required String packageName,
    required double rewardAmount, // هذه هي تكلفة الشراء
    required double totalReward,
    required double dailyReward,
    required int durationDays,
    required String paymentMethod,
    Map<String, dynamic>? metadata,
  }) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) throw RewardsException('يجب تسجيل الدخول أولاً');

    await _checkMaintenance();
    await _checkRateLimit(userId, 'purchase');
    await _checkSuspiciousActivity(userId, 'purchase');

    final now = DateTime.now();

    final activeReward = await _firestore.runTransaction((transaction) async {
      // 1. التحقق من الرصيد والخصم
      final userRef = _firestore.collection('users').doc(userId);
      final userDoc = await transaction.get(userRef);

      await _validateFunds(userId, rewardAmount, paymentMethod,
          userDoc: userDoc);
      await _deductFunds(transaction, userId, rewardAmount, paymentMethod,
          userDoc: userDoc);

      // 2. حساب هدية الباقة بحسب قيمة الخطة
      final bonusGift = _calculatePackageGift(rewardAmount, paymentMethod);
      final activeReward = ActiveReward(
        id: '',
        userId: userId,
        packageName: packageName,
        rewardAmount: rewardAmount,
        totalReward: totalReward,
        dailyReward: dailyReward,
        startTime: now,
        endTime: now.add(Duration(days: durationDays)),
        status: RewardsStatus.active,
        paymentMethod: paymentMethod,
        metadata: {
          ...?metadata,
          'purchase_at': FieldValue.serverTimestamp(),
          'bonusGift': bonusGift,
        },
      );

      // 3. حفظ المكافأة في مجموعة المستخدم
      final rewardCollRef =
          userRef.collection(RewardsConstants.collectionActiveRewards);
      final newDocRef = rewardCollRef.doc();

      transaction.set(newDocRef, activeReward.toMap());

      // 4. تسجيل في سجل العمليات (Audit Log)
      await _auditService.logEvent(
        action: 'package_purchase',
        eventType: AuditEventType.paymentProcessed,
        severity: AuditSeverity.medium,
        details: {
          'packageName': packageName,
          'cost': rewardAmount,
          'currency': paymentMethod,
          'rewardId': newDocRef.id,
        },
      );

      // 5. التحقق من الإنجازات بعد الشراء
      checkAndUnlockAchievements(userId);

      return activeReward.copyWith(id: newDocRef.id);
    });

    await _logSecurityEvent(userId, 'package_purchase', {
      'packageName': packageName,
      'cost': rewardAmount,
      'currency': paymentMethod,
      'rewardId': activeReward.id,
    });

    return activeReward;
  }

  int _calculatePackageGift(double rewardAmount, String paymentMethod) {
    if (paymentMethod != 'points') return 0;
    if (rewardAmount >= 1000000) return 15;
    if (rewardAmount >= 500000) return 10;
    if (rewardAmount >= 100000) return 5;
    return 0;
  }

  /// تنظيف المكافآت منتهية الصلاحية
  Future<void> cleanupExpiredRewards() async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    try {
      final activeRewardsSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection(RewardsConstants.collectionActiveRewards)
          .get();

      for (var doc in activeRewardsSnapshot.docs) {
        final reward = ActiveReward.fromMap(doc.data(), doc.id);
        if (reward.isExpired) {
          await doc.reference.update({
            'status': 'completed',
            'completedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
    } catch (e) {
      debugPrint('Error cleaning up expired rewards: $e');
    }
  }

  /// تفعيل المكافأة اليومية بعد مرور 24 ساعة
  Future<void> activateDailyReward(String rewardId) async {
    await _checkMaintenance();
    final userId = _auth.currentUser?.uid;
    if (userId != null) {
      await _checkRateLimit(userId, 'daily_reward');
    }
    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('activateLoyaltyGift');
    await callable.call({'rewardId': rewardId});
  }

  /// شراء وتفعيل باقة الولاء عبر الخادم
  Future<void> purchaseLoyaltyPackage(String packageId) async {
    await _checkMaintenance();
    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('purchaseLoyaltyPackage');
    await callable.call({'packageId': packageId});
  }

  /// معالجة جميع المكافآت المستحقة للمستخدم (بما في ذلك تحويل الـ 31 يوماً)
  Future<double> processDueDailyRewardsForUser(String userId,
      {bool isManualActivation = false}) async {
    final now = DateTime.now();
    double totalProcessed = 0;

    final snapshot = await _firestore
        .collection('users')
        .doc(userId)
        .collection(RewardsConstants.collectionActiveRewards)
        .get();

    for (var doc in snapshot.docs) {
      final reward = ActiveReward.fromMap(doc.data(), doc.id);

      // 1. فحص انتهاء دورة الـ 30 يوماً للتحويل التلقائي للنجوم
      final expiryThreshold = reward.startTime.add(const Duration(days: 30));
      if (now.isAfter(expiryThreshold)) {
        // تتم تصفية الباقة المنتهية بواسطة Cloud Function المجدولة.
        // لا يكتب العميل في المحفظة أو ينقل الباقة إلى الأرشيف.
        continue; // انتقل للباقة التالية بعد تصفية الحالية
      }

      // 2. معالجة الربح اليومي
      if (reward.remainingDays > 0 && reward.status == RewardsStatus.active) {
        bool shouldProcess = false;
        if (reward.lastRewardDate == null) {
          if (isManualActivation) shouldProcess = true;
        } else {
          final nextAvailable =
              reward.lastRewardDate!.add(const Duration(hours: 24));
          if (now.isAfter(nextAvailable)) {
            shouldProcess = true;
          }
        }

        if (shouldProcess && isManualActivation) {
          try {
            await activateDailyReward(doc.id);
            totalProcessed += reward.dailyReward;
          } catch (e) {
            debugPrint('Skipping reward ${doc.id}: $e');
          }
        }
      }
    }

    return totalProcessed;
  }

  /// معالجة انتهاء الباقة (بعد 31 يوم) وتحويل النقاط لنجوم
  Future<void> finalizeAndConvertPackage(String rewardId) async {
    await completeReward(rewardId);
    return;
  }

  // --- دوال مساعدة خاصة (Private Helpers) ---

  Future<void> _validateFunds(String userId, double amount, String currency,
      {DocumentSnapshot? userDoc}) async {
    final doc =
        userDoc ?? await _firestore.collection('users').doc(userId).get();
    if (!doc.exists) throw RewardsException('المستخدم غير موجود');

    final data = doc.data() as Map<String, dynamic>;
    double balance = 0;

    if (currency == RewardsConstants.currencyGems) {
      balance = _parseDouble(data['rewardGems'] ??
          data[RewardsConstants.walletGemsField] ??
          data['harvest_wallet'] ??
          data['harvestWallet'] ??
          0);
    } else if (currency == RewardsConstants.currencyStars) {
      balance = _parseDouble(data['rewardStars'] ??
          data[RewardsConstants.walletStarsField] ??
          data['harvest_stars_wallet'] ??
          data['starsHarvestWallet'] ??
          0);
    } else if (currency == 'points') {
      balance = _parseDouble(data['points_wallet'] ?? 0);
    }

    if (balance < amount) throw RewardsException('رصيد $currency غير كافٍ');
  }

  Future<void> _deductFunds(
      Transaction transaction, String userId, double amount, String currency,
      {DocumentSnapshot? userDoc}) async {
    final userRef = _firestore.collection('users').doc(userId);
    String field = '';

    if (currency == RewardsConstants.currencyGems) {
      field = RewardsConstants.walletGemsField;
    } else if (currency == RewardsConstants.currencyStars) {
      field = RewardsConstants.walletStarsField;
    } else if (currency == 'points') {
      field = 'points_wallet';
    }

    if (field.isNotEmpty) {
      final updates = <String, dynamic>{
        field: FieldValue.increment(-amount),
      };

      // للتوافق مع المسميات القديمة إذا وجدت
      if (field == RewardsConstants.walletGemsField) {
        updates['rewardGems'] = FieldValue.increment(-amount);
        updates['harvest_wallet'] = FieldValue.increment(-amount); // للتوافقية
        updates['harvestWallet'] = FieldValue.increment(-amount); // للتوافقية
      }
      if (field == RewardsConstants.walletStarsField) {
        updates['rewardStars'] = FieldValue.increment(-amount);
        updates['harvest_stars_wallet'] =
            FieldValue.increment(-amount); // للتوافقية
        updates['starsHarvestWallet'] =
            FieldValue.increment(-amount); // للتوافقية
      }

      transaction.update(userRef, updates);
    }
  }

  Future<void> addRewardToWallet(
      String userId, double amount, String currency) async {
    await _firestore.runTransaction((transaction) async {
      await _addRewardToWallet(transaction, userId, amount, currency);
    });
  }

  Future<void> _addRewardToWallet(Transaction transaction, String userId,
      double amount, String currency) async {
    final userRef = _firestore.collection('users').doc(userId);
    String field = '';

    if (currency == RewardsConstants.currencyGems) {
      field = RewardsConstants.walletGemsField;
    } else if (currency == RewardsConstants.currencyStars) {
      field = RewardsConstants.walletStarsField;
    }

    if (field.isNotEmpty) {
      final updates = <String, dynamic>{
        field: FieldValue.increment(amount),
      };

      if (field == RewardsConstants.walletGemsField) {
        updates[RewardsConstants.rewardPointsField] =
            FieldValue.increment(amount);
        updates['rewardGems'] = FieldValue.increment(amount);
        updates['harvest_wallet'] = FieldValue.increment(amount); // للتوافقية
        updates['harvestWallet'] = FieldValue.increment(amount); // للتوافقية
      }
      if (field == RewardsConstants.walletStarsField) {
        updates['rewardStars'] = FieldValue.increment(amount);
        updates['harvest_stars_wallet'] =
            FieldValue.increment(amount); // للتوافقية
        updates['starsHarvestWallet'] =
            FieldValue.increment(amount); // للتوافقية
      }

      transaction.update(userRef, updates);
    }
  }

  Future<void> completeReward(String rewardId) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;
    await _firestore.runTransaction((transaction) async {
      final ref = _firestore
          .collection('users')
          .doc(userId)
          .collection(RewardsConstants.collectionActiveRewards)
          .doc(rewardId);
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;
      final completed = _firestore
          .collection('users')
          .doc(userId)
          .collection(RewardsConstants.collectionCompletedRewards)
          .doc(rewardId);
      transaction.set(completed, {
        ...snapshot.data()!,
        'status': 'completed',
        'completedAt': FieldValue.serverTimestamp(),
        'finalizationReason': 'endTime_reached',
      });
      transaction.delete(ref);
    });
  }

  // --- نظام الإنجازات (Achievements) ---

  /// جلب إنجازات المستخدم
  Stream<List<RewardAchievement>> getUserAchievements(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection(RewardsConstants.collectionAchievements)
        .orderBy('unlockedAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => RewardAchievement.fromMap(doc.data(), doc.id))
            .toList());
  }

  /// التحقق وتفعيل الإنجازات المحققة
  Future<void> checkAndUnlockAchievements(String userId) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      if (!userDoc.exists) return;
      final userData = userDoc.data()!;

      final achievementsRef = _firestore
          .collection('users')
          .doc(userId)
          .collection(RewardsConstants.collectionAchievements);

      // 1. إنجاز جامع النجوم (أكثر من 100,000 نجمة)
      double totalStars = _parseDouble(
          userData[RewardsConstants.walletStarsField] ??
              userData['harvest_stars_wallet'] ??
              0);
      if (totalStars >= 100000) {
        await _unlockIfNew(achievementsRef, 'star_collector', {
          'title': 'جامع النجوم',
          'description': 'حصدت أكثر من 100,000 نجمة ملكية',
          'icon': 'stars',
          'rewardGems': 10,
        });
      }

      // 2. إنجاز المستثمر الذهبي (3 باقات نشطة)
      final activeSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection(RewardsConstants.collectionActiveRewards)
          .where('status', isEqualTo: 'active')
          .get();
      if (activeSnapshot.docs.length >= 3) {
        await _unlockIfNew(achievementsRef, 'golden_investor', {
          'title': 'المستثمر الذهبي',
          'description': 'تمتلك 3 باقات نشطة في وقت واحد',
          'icon': 'workspace_premium',
          'rewardGems': 100,
        });
      }

      // 3. إنجاز المواظب الملكي (سجل مكافأة 7 أيام)
      final logsSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('reward_daily_logs')
          .limit(7)
          .get();
      if (logsSnapshot.docs.length >= 7) {
        await _unlockIfNew(achievementsRef, 'royal_constant', {
          'title': 'المواظب الملكي',
          'description': 'التزمت بالمكافأة اليومية لمدة 7 أيام',
          'icon': 'event_available',
          'rewardGems': 20,
        });
      }
    } catch (e) {
      debugPrint('Error checking achievements: $e');
    }
  }

  Future<void> _unlockIfNew(
      CollectionReference ref, String id, Map<String, dynamic> data) async {
    final doc = await ref.doc(id).get();
    if (!doc.exists) {
      await ref.doc(id).set({
        ...data,
        'userId': ref.parent!.id,
        'unlockedAt': FieldValue.serverTimestamp(),
        'isClaimed': false,
      });

      // إرسال إشعار بفتح إنجاز جديد
      await NotificationsService.sendNotification(
        userId: ref.parent!.id,
        title: 'إنجاز جديد! 🏆',
        message: 'لقد فتحت إنجاز "${data['title']}". اذهب للمطالبة بمكافأتك.',
        type: 'achievement_unlocked',
      );
    }
  }

  /// المطالبة بمكافأة الإنجاز
  Future<void> claimAchievementReward(String achievementId) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    await _firestore.runTransaction((transaction) async {
      final achRef = _firestore
          .collection('users')
          .doc(userId)
          .collection(RewardsConstants.collectionAchievements)
          .doc(achievementId);

      final doc = await transaction.get(achRef);
      if (!doc.exists) throw RewardsException('الإنجاز غير موجود');

      final data = doc.data()!;
      if (data['isClaimed'] == true) {
        throw RewardsException('تم استلام المكافأة مسبقاً');
      }

      double reward = _parseDouble(data['rewardGems']);

      // 1. إضافة المكافأة للمحفظة (نقاط)
      await _addRewardToWallet(
          transaction, userId, reward, RewardsConstants.currencyGems);

      // 2. تحديث حالة الإنجاز
      transaction.update(achRef, {
        'isClaimed': true,
        'claimedAt': FieldValue.serverTimestamp(),
      });

      // 3. تسجيل في Audit Log
      await _auditService.logEvent(
        action: 'achievement_claim',
        eventType: AuditEventType.rewardClaimed,
        severity: AuditSeverity.low,
        details: {
          'achievementId': achievementId,
          'amount': reward,
        },
      );
    });
  }

  /// حساب رسم تفعيل الباقة
  static double getPackageActivationFee() {
    return RewardsConstants.packageActivationCost;
  }

  /// حساب تكلفة الشراء
  static Map<String, double> getPurchaseCostBreakdown(double baseCost) {
    return {
      'base_cost': baseCost,
      'tax': 0.0,
      'global_support': 0.0,
      'total_cost': baseCost,
    };
  }
}
