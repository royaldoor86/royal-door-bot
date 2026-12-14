import 'package:cloud_functions/cloud_functions.dart';

/// نتيجة التحقق
class VerificationResult {
  final String userId;
  final String royalId;
  final String? assignmentSource;
  final DateTime? assignedAt;
  final bool isSpecialId;
  final String? issue;
  final String? recommendation;
  final String status;

  VerificationResult({
    required this.userId,
    required this.royalId,
    this.assignmentSource,
    this.assignedAt,
    required this.isSpecialId,
    this.issue,
    this.recommendation,
    required this.status,
  });

  factory VerificationResult.fromMap(Map<String, dynamic> data) {
    return VerificationResult(
      userId: data['userId'] ?? '',
      royalId: data['royalId'] ?? 'N/A',
      assignmentSource: data['assignmentSource'],
      assignedAt: data['assignedAt'] != null 
          ? DateTime.parse(data['assignedAt']) 
          : null,
      isSpecialId: data['isSpecialId'] ?? false,
      issue: data['issue'],
      recommendation: data['recommendation'],
      status: data['status'] ?? 'unknown',
    );
  }

  bool get isOk => status == 'ok';
  bool get hasError => status == 'error';

  @override
  String toString() {
    final buffer = StringBuffer();
    buffer.writeln('📋 نتيجة التحقق:');
    buffer.writeln('   UserID: $userId');
    buffer.writeln('   Royal ID: $royalId');
    buffer.writeln('   Assignment Source: $assignmentSource');
    buffer.writeln('   Assigned At: ${assignedAt ?? "N/A"}');
    buffer.writeln('   Is Special ID: $isSpecialId');
    
    if (hasError) {
      buffer.writeln('\n❌ مشكلة: $issue');
      buffer.writeln('   التوصية: $recommendation');
    } else {
      buffer.writeln('\n✅ لا توجد مشاكل');
    }
    
    return buffer.toString();
  }
}

/// خدمة التحقق من استمرارية الرقم المميز
class RoyalIdVerificationService {
  final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(region: 'us-central1');

  /// التحقق من مستخدم محدد
  Future<VerificationResult> verifyUser(String userId) async {
    try {
      final callable = _functions.httpsCallable('verifyRoyalIdPersistence');
      final result = await callable.call({
        'targetUserId': userId,
      });

      final data = result.data as Map<String, dynamic>;
      return VerificationResult.fromMap(data);
    } catch (e) {
      return VerificationResult(
        userId: userId,
        royalId: 'Error',
        assignmentSource: null,
        assignedAt: null,
        isSpecialId: false,
        issue: 'خطأ في الاتصال بالخادم',
        recommendation: e.toString(),
        status: 'error',
      );
    }
  }

  /// التحقق من المستخدم الحالي
  Future<VerificationResult> verifyCurrentUser() async {
    try {
      final callable = _functions.httpsCallable('verifyRoyalIdPersistence');
      final result = await callable.call({});

      final data = result.data as Map<String, dynamic>;
      return VerificationResult.fromMap(data);
    } catch (e) {
      return VerificationResult(
        userId: 'unknown',
        royalId: 'Error',
        assignmentSource: null,
        assignedAt: null,
        isSpecialId: false,
        issue: 'خطأ في الاتصال بالخادم',
        recommendation: e.toString(),
        status: 'error',
      );
    }
  }
}
