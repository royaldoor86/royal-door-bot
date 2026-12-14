import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../constants/rewards_constants.dart';

class RewardsSeedingService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static Future<void> seedPackages() async {
    final List<Map<String, dynamic>> packagesData = [
      {
        'id': 'durra',
        'name': 'الدر',
        'cost_points': 38500,
        'cost_stars': 100000,
        'monthly_bonus_points': 1900,
        'total_points': 40400,
        'total_stars_after': 105000, // 100k + 5k profit
        'sort': 1,
      },
      {
        'id': 'morjan',
        'name': 'المرجان',
        'cost_points': 77000,
        'cost_stars': 200000,
        'monthly_bonus_points': 3800,
        'total_points': 80800,
        'total_stars_after': 210000,
        'sort': 2,
      },
      {
        'id': 'aqeeq',
        'name': 'العقيق',
        'cost_points': 115000,
        'cost_stars': 300000,
        'monthly_bonus_points': 5700,
        'total_points': 121000,
        'total_stars_after': 315000,
        'sort': 3,
      },
      {
        'id': 'crystal',
        'name': 'الكريستال',
        'cost_points': 192000,
        'cost_stars': 500000,
        'monthly_bonus_points': 9600,
        'total_points': 201600,
        'total_stars_after': 525000,
        'sort': 4,
      },
      {
        'id': 'zabarjad',
        'name': 'الزبرجد',
        'cost_points': 288000,
        'cost_stars': 750000,
        'monthly_bonus_points': 14400,
        'total_points': 302400,
        'total_stars_after': 787500,
        'sort': 5,
      },
      {
        'id': 'lulu',
        'name': 'اللؤلؤ',
        'cost_points': 385000,
        'cost_stars': 1000000,
        'monthly_bonus_points': 19200,
        'total_points': 404200,
        'total_stars_after': 1050000,
        'sort': 6,
      },
      {
        'id': 'fayrouz',
        'name': 'الفيروز',
        'cost_points': 462000,
        'cost_stars': 1200000,
        'monthly_bonus_points': 23000,
        'total_points': 484600,
        'total_stars_after': 1260000,
        'sort': 7,
      },
      {
        'id': 'almas',
        'name': 'الماس',
        'cost_points': 500000,
        'cost_stars': 1300000,
        'monthly_bonus_points': 25000,
        'total_points': 525000,
        'total_stars_after': 1365000,
        'sort': 8,
      },
      {
        'id': 'zumurrud',
        'name': 'الزمرد',
        'cost_points': 538000,
        'cost_stars': 1400000,
        'monthly_bonus_points': 27000,
        'total_points': 565000,
        'total_stars_after': 1470000,
        'sort': 9,
      },
      {
        'id': 'yaqoot',
        'name': 'الياقوت',
        'cost_points': 577000,
        'cost_stars': 1500000,
        'monthly_bonus_points': 29000,
        'total_points': 606000,
        'total_stars_after': 1575000,
        'sort': 10,
      },
    ];

    final batch = _firestore.batch();
    for (var data in packagesData) {
      final docRef = _firestore
          .collection(RewardsConstants.collectionPackages)
          .doc(data['id']);

      // حساب الربح اليومي: الإجمالي / 30 يوم
      double dailyGems = (data['total_points'] as num) / 30;

      batch.set(docRef, {
        'name': data['name'],
        'cost': data['cost_points'], // الافتراضي شراء بالنقاط
        'stars_cost': data['cost_stars'],
        'daily_reward': dailyGems,
        'total_reward': data['total_points'],
        'conversion_stars': data['total_stars_after'],
        'durationDays': 30,
        'isActive': true,
        'sortOrder': data['sort'],
        'currency': 'points',
        'metadata': {
          'monthly_profit_points': data['monthly_bonus_points'],
        }
      });
    }

    await batch.commit();
    debugPrint('✅ تم تحديث كافة الباقات الملكية بنجاح');
  }
}
