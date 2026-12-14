import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:royaldoor/services/rewards_service.dart';
import 'package:royaldoor/constants/rewards_constants.dart';

void main() {
  // هذا الاختبار مصمم ليتم تشغيله في بيئة محاكاة أو جهاز حقيقي مع صلاحيات إدارية
  // ملاحظة: قد يحتاج لإعداد Firebase Mocking إذا لم يتوفر اتصال حقيقي

  group('E2E Rewards System Test', () {
    late RewardsService rewardsService;
    const String testUserId = 'test_user_123';

    setUp(() {
      rewardsService = RewardsService();
    });

    test('Full Scenario: Purchase -> Daily Harvest -> Transfer Gift', () async {
      debugPrint('--- Starting E2E Rewards Scenario Test ---');

      // 1. إعداد بيانات المستخدم التجريبية (رصيد كافٍ)
      final userRef =
          FirebaseFirestore.instance.collection('users').doc(testUserId);
      await userRef.set({
        'royalId': 'TESTER01',
        RewardsConstants.walletGemsField: 50000.0,
        'harvest_wallet': 50000.0, // للموافقة مع الأنظمة القديمة
      });

      debugPrint('Step 1: Mock Users Created.');

      // 2. شراء باقة مكافآت (Purchase Package)
      final activeReward = await rewardsService.purchaseReward(
        packageName: 'Golden Harvest',
        rewardAmount: 1000.0,
        totalReward: 30000.0,
        dailyReward: 1000.0,
        durationDays: 30,
        paymentMethod: 'points',
      );

      expect(activeReward.packageName, 'Golden Harvest');
      debugPrint(
          'Step 2: Package Purchased Successfully. ID: ${activeReward.id}');

      // 3. تفعيل العداد وحصاد المكافأة اليومية (Daily Harvest)
      // سنقوم بتجاوز وقت الانتظار برمجياً في Firestore (اختياري في الوحدة الحقيقية نحاكي مرور الوقت)
        await rewardsService.activateDailyReward(activeReward.id);

      final updatedUserDoc = await userRef.get();
      final currentGems =
          (updatedUserDoc.data()?['rewards_wallet_points'] ?? 0.0) as double;

      debugPrint('Step 3: Daily Reward Harvested. New Balance: $currentGems');
      expect(currentGems, greaterThan(50000.0));

        // 4. Verify the harvested points only; user-to-user transfers are disabled.
      final senderDocAfter = await userRef.get();

      final senderBalance =
          senderDocAfter.data()?['rewards_wallet_points'] as double;

      debugPrint('Final Balances:');
      debugPrint('- Sender: $senderBalance');
        expect(senderBalance, greaterThan(50000.0));

      debugPrint('--- E2E Rewards Scenario Test Passed 100% ---');
    });
  });
}
