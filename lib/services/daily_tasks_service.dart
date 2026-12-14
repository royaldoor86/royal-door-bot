import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'session_management_service.dart';

class DailyTasksService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// التأكد من وجود مستخدم مسجل الدخول
  static Future<User> requireAuthenticatedUser() async {
    return SessionManagementService.requireAuthenticatedUser();
  }

  /// تحديث بيانات المستخدم والتحقق من صلاحية الجلسة
  static Future<User> refreshAuthenticatedUser() async {
    return SessionManagementService.refreshAuthenticatedUser();
  }

  static Future<String> createTaskAdSession(String taskId) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('createDailyTaskAdSession')
        .call(<String, dynamic>{'taskId': taskId});
    final data = result.data;
    if (data is! Map || data['sessionId'] is! String) {
      throw StateError('تعذر إنشاء جلسة إعلان المهمة');
    }
    return data['sessionId'] as String;
  }

  /// الاستماع لحالة المهام المكتملة للمستخدم الحالي
  static Stream<DocumentSnapshot<Map<String, dynamic>>> dailyTasksStream(
      String uid) {
    final dayKey = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    return _firestore
        .collection('daily_tasks')
        .doc(uid)
        .collection('days')
        .doc(dayKey)
        .snapshots();
  }

  /// جلب قوالب المهام المتاحة
  static Future<List<Map<String, dynamic>>> fetchTasksTemplate(
      {String lang = 'ar'}) async {
    try {
      final doc =
          await _firestore.collection('daily_tasks_templates').doc(lang).get();
      if (!doc.exists) {
        // إذا لم يكن القالب موجوداً، نقوم بإنشائه فوراً لضمان عمل الصفحة
        await setupAdTasks();
        final newDoc = await _firestore
            .collection('daily_tasks_templates')
            .doc(lang)
            .get();
        final data = newDoc.data();
        return data != null && data['tasks'] != null
            ? List<Map<String, dynamic>>.from(data['tasks'])
            : [];
      }
      final data = doc.data();
      if (data == null || data['tasks'] == null) return [];
      return List<Map<String, dynamic>>.from(data['tasks']);
    } catch (e) {
      debugPrint("Error fetching tasks template: $e");
      return []; // إرجاع قائمة فارغة بدلاً من تعليق التطبيق
    }
  }

  /// إعداد أولي للمهمات (10 مهمات لزيادة الهدايا)
  static Future<void> setupAdTasks() async {
    final List tasks = [
      {
        'category': 'المهام الملكية اليومية',
        'tasks': [
          {
            'id': 'ad_task_1',
            'title': 'المهمة 1: دعم المملكة',
            'desc': '5 نجوم 🪙 ملكية',
            'type': 'star',
            'reward': 5,
            'isAd': true,
            'order': 1
          },
          {
            'id': 'ad_task_2',
            'title': 'المهمة 2: كنز الياقوت',
            'desc': '5 نقاط زرقاء',
            'type': 'point',
            'reward': 5,
            'isAd': true,
            'order': 2
          },
          {
            'id': 'ad_task_3',
            'title': 'المهمة 3: هدية الملوك',
            'desc': '7 نجوم 🪙 ملكية',
            'type': 'star',
            'reward': 7,
            'isAd': true,
            'order': 3
          },
          {
            'id': 'ad_task_4',
            'title': 'المهمة 4: نقطة التاج',
            'desc': '7 نقاط زرقاء',
            'type': 'point',
            'reward': 7,
            'isAd': true,
            'order': 4
          },
          {
            'id': 'ad_task_5',
            'title': 'المهمة 5: وسام الاستحقاق',
            'desc': '10 نجوم 🪙 ملكية',
            'type': 'star',
            'reward': 10,
            'isAd': true,
            'order': 5
          },
          {
            'id': 'ad_task_6',
            'title': 'المهمة 6: الياقوت النادر',
            'desc': '10 نقاط زرقاء',
            'type': 'point',
            'reward': 10,
            'isAd': true,
            'order': 6
          },
          {
            'id': 'ad_task_7',
            'title': 'المهمة 7: ثروة القصر',
            'desc': '12 نجوم 🪙 ملكية',
            'type': 'star',
            'reward': 12,
            'isAd': true,
            'order': 7
          },
          {
            'id': 'ad_task_8',
            'title': 'المهمة 8: ماسة الامبراطور',
            'desc': '12 منقطة زرقاء',
            'type': 'point',
            'reward': 12,
            'isAd': true,
            'order': 8
          },
          {
            'id': 'ad_task_9',
            'title': 'المهمة 9: خبرة ملكية',
            'desc': '15 خبرة XP',
            'type': 'xp',
            'reward': 15,
            'isAd': true,
            'order': 9
          },
          {
            'id': 'ad_task_10',
            'title': 'المهمة 10: الجائزة الكبرى',
            'desc': '20 خبرة XP',
            'type': 'xp',
            'reward': 20,
            'isAd': true,
            'order': 10
          },
        ]
      }
    ];
    await _firestore
        .collection('daily_tasks_templates')
        .doc('ar')
        .set({'tasks': tasks});
  }
}
