import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// نتيجة التحقق
class VerificationResult {
  final String userId;
  final String royalId;
  final String? assignmentSource;
  final Timestamp? assignedAt;
  final bool isSpecialId;
  final bool hasCustomId;
  final String? issue;
  final String? recommendation;

  VerificationResult({
    required this.userId,
    required this.royalId,
    this.assignmentSource,
    this.assignedAt,
    required this.isSpecialId,
    required this.hasCustomId,
    this.issue,
    this.recommendation,
  });

  @override
  String toString() {
    final buffer = StringBuffer();
    buffer.writeln('📋 نتيجة التحقق:');
    buffer.writeln('   UserID: $userId');
    buffer.writeln('   Royal ID: $royalId');
    buffer.writeln('   Assignment Source: $assignmentSource');
    buffer.writeln('   Assigned At: ${assignedAt?.toDate() ?? "N/A"}');
    buffer.writeln('   Is Special ID: $isSpecialId');
    buffer.writeln('   Has Custom ID Flag: $hasCustomId');
    
    if (issue != null) {
      buffer.writeln('\n❌ مشكلة: $issue');
      buffer.writeln('   التوصية: $recommendation');
    } else {
      buffer.writeln('\n✅ لا توجد مشاكل');
    }
    
    return buffer.toString();
  }
}

/// سكريبت التحقق من استمرارية الرقم المميز
/// يمكن تشغيله من داخل التطبيق عبر debug console
class RoyalIdPersistenceVerifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// التحقق من مستخدم واحد
  Future<VerificationResult> verifyUser(String userId) async {
    final userDoc = await _db.collection('users').doc(userId).get();
    
    if (!userDoc.exists) {
      return VerificationResult(
        userId: userId,
        royalId: 'N/A',
        assignmentSource: null,
        assignedAt: null,
        isSpecialId: false,
        hasCustomId: false,
        issue: 'المستخدم غير موجود',
        recommendation: 'تحقق من UID المستخدم',
      );
    }

    final userData = userDoc.data() as Map<String, dynamic>;
    final royalId = userData['royalId']?.toString() ?? 'N/A';
    final assignmentSource = userData['royalIdAssignmentSource']?.toString();
    final assignedAt = userData['royalIdAssignedAt'] as Timestamp?;
    final hasCustomId = userData['hasCustomId'] == true;

    String? issue;
    String? recommendation;

    // التحقق من أن المستخدم لديه رقم مميز
    if (royalId.isEmpty || royalId == 'N/A') {
      issue = 'المستخدم لا يملك رقم مميز';
      recommendation = 'يجب أن يكون لدى كل مستخدم رقم مميز';
    }

    // التحقق من أن الرقم من special_ids
    final isSpecialId = assignmentSource?.startsWith('special_ids/') ?? false;

    if (isSpecialId) {
      // التحقق من أن الرقم لا يزال محجوزاً في special_ids
      final docId = assignmentSource!.split('/')[1];
      final specialDoc = await _db.collection('special_ids').doc(docId).get();
      
      if (specialDoc.exists) {
        final specialData = specialDoc.data() as Map<String, dynamic>;
        final isSold = specialData['isSold'] == true;
        final ownerUid = specialData['ownerUid']?.toString();

        if (!isSold) {
          issue = 'الرقم المميز محجوز في special_ids لكن isSold = false';
          recommendation = 'يجب أن يكون isSold = true للرقم المباع';
        }

        if (ownerUid != userId) {
          issue = 'الرقم المميز محجوز لمستخدم آخر';
          recommendation = 'ownerUid في special_ids هو $ownerUid بينما المستخدم الحالي هو $userId';
        }
      } else {
        issue = 'مستند special_ids غير موجود';
        recommendation = 'تم حذف مستند الرقم المميز من المتجر';
      }
    }

    // التحقق من التزامن بين royalId و shortId
    final shortId = userData['shortId']?.toString();
    if (royalId != 'N/A' && royalId != shortId) {
      issue = 'عدم تطابق بين royalId و shortId';
      recommendation = 'royalId: $royalId, shortId: $shortId';
    }

    return VerificationResult(
      userId: userId,
      royalId: royalId,
      assignmentSource: assignmentSource,
      assignedAt: assignedAt,
      isSpecialId: isSpecialId,
      hasCustomId: hasCustomId,
      issue: issue,
      recommendation: recommendation,
    );
  }

  /// إصلاح بيانات مستخدم
  Future<void> repairUser(String userId) async {
    final result = await verifyUser(userId);
    if (result.issue == null) return;

    debugPrint('🛠️ إصلاح المستخدم $userId...');
    final updates = <String, dynamic>{};

    if (result.issue!.contains('shortId')) {
      updates['shortId'] = result.royalId;
    }

    if (result.isSpecialId) {
      final docId = result.assignmentSource!.split('/')[1];
      await _db.collection('special_ids').doc(docId).update({
        'isSold': true,
        'ownerUid': userId,
      });
      updates['hasCustomId'] = true;
    }

    if (updates.isNotEmpty) {
      await _db.collection('users').doc(userId).update(updates);
      debugPrint('✅ تم إصلاح $userId: $updates');
    }
  }

  /// التحقق من جميع المستخدمين الذين لديهم أرقام مميزة من المتجر
  Future<List<VerificationResult>> verifyAllSpecialIdUsers() async {
    debugPrint('🔍 جلب المستخدمين الذين لديهم أرقام مميزة من المتجر...');
    
    final snapshot = await _db
        .collection('users')
        .where('royalIdAssignmentSource', isGreaterThanOrEqualTo: 'special_ids/')
        .where('royalIdAssignmentSource', isLessThanOrEqualTo: 'special_ids/\uf8ff')
        .get();

    debugPrint('📊 تم العثور على ${snapshot.docs.length} مستخدم');

    final results = <VerificationResult>[];

    for (final doc in snapshot.docs) {
      final result = await verifyUser(doc.id);
      results.add(result);
      
      if (result.issue != null) {
        debugPrint('❌ ${doc.id}: ${result.issue}');
        debugPrint('   ${result.recommendation}');
      } else {
        debugPrint('✅ ${doc.id}: ${result.royalId} - سليم');
      }
    }

    return results;
  }

  /// التحقق من جميع الأرقام المميزة في المتجر
  Future<void> verifySpecialIdsCollection() async {
    debugPrint('🔍 التحقق من مجموعة special_ids...');
    
    final snapshot = await _db.collection('special_ids').get();
    debugPrint('📊 تم العثور على ${snapshot.docs.length} رقم مميز في المتجر');

    var issues = 0;

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final isSold = data['isSold'] == true;
      final ownerUid = data['ownerUid']?.toString();
      final royalId = data['royalId']?.toString() ?? data['value']?.toString();

      if (isSold && ownerUid != null) {
        // التحقق من أن المالك لا يزال يملك الرقم
        final userDoc = await _db.collection('users').doc(ownerUid).get();
        if (userDoc.exists) {
          final userData = userDoc.data()!;
          final userRoyalId = userData['royalId']?.toString();
          
          if (userRoyalId != royalId) {
            debugPrint('❌ ${doc.id}: الرقم $royalId مباع لـ $ownerUid لكن المستخدم يملك $userRoyalId');
            issues++;
          }
        } else {
          debugPrint('❌ ${doc.id}: الرقم $royalId مباع لمستخدم غير موجود $ownerUid');
          issues++;
        }
      }
    }

    if (issues == 0) {
      debugPrint('✅ جميع الأرقام المميزة في المتجر سليمة');
    } else {
      debugPrint('⚠️ تم العثور على $issues مشكلة');
    }
  }
}

/// دالة مساعدة للتحقق السريع من مستخدم
Future<void> quickVerify(String userId) async {
  final verifier = RoyalIdPersistenceVerifier();
  final result = await verifier.verifyUser(userId);
  debugPrint(result.toString());
}
