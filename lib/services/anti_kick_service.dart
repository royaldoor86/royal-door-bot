import 'package:cloud_firestore/cloud_firestore.dart';
import 'royal_privilege_service.dart';

class AntiKickService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// هل المستخدم محمي بمضاد الطرد؟ (امتياز anti_kick أو الحقل hasAntiKick)
  static bool _hasAntiKick(Map<String, dynamic> data) {
    if (data['hasAntiKick'] == true) return true;
    final userLevel = (data['userLevel'] ?? data['level'] ?? 1) is num
        ? ((data['userLevel'] ?? data['level']) as num).toInt()
        : 1;
    return RoyalPrivilegeService.hasPrivilege(
      userLevel: userLevel,
      privilegeSettings:
          Map<String, dynamic>.from(data['privilegeSettings'] as Map? ?? {}),
      privileges: data['privileges'] as List? ?? const [],
      id: 'anti_kick',
    );
  }

  static Future<bool> canKickUser(String targetUserId, String currentUserId) async {
    try {
      // Check if target user has anti-kick protection
      final targetDoc = await _db.collection('users').doc(targetUserId).get();
      if (!targetDoc.exists) return true;

      final data = targetDoc.data() ?? <String, dynamic>{};
      final hasAntiKick = _hasAntiKick(data);
      
      // Admins can always kick
      final currentDoc = await _db.collection('users').doc(currentUserId).get();
      if (!currentDoc.exists) return true;

      final currentData = currentDoc.data();
      final isAdmin = currentData?['isAdmin'] ?? false;
      
      if (isAdmin) return true;
      
      return !hasAntiKick;
    } catch (e) {
      return true; // Allow kick on error
    }
  }

  static Future<void> logKickAttempt(String targetUserId, String currentUserId, bool success) async {
    try {
      await _db.collection('kick_logs').add({
        'targetUserId': targetUserId,
        'currentUserId': currentUserId,
        'success': success,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // Ignore logging errors
    }
  }
}
