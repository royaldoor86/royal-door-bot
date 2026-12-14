import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';

/// خدمة إدارة الألعاب وتتبع النتائج
/// Game service for managing games and tracking scores
class GameService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // الحصول على المستخدم الحالي
  User? get currentUser => _auth.currentUser;

  // التحقق من تسجيل الدخول
  bool get isAuthenticated => currentUser != null;

  // الحصول على معرف المستخدم
  String? get userId => currentUser?.uid;

  /// بدء جلسة لعبة جديدة
  /// Start a new game session
  Future<String> startGameSession({
    required String gameType,
    required String categoryId,
    Map<String, dynamic>? metadata,
  }) async {
    if (!isAuthenticated) {
      throw Exception('User must be authenticated to start a game session');
    }

    try {
      final sessionRef = await _firestore.collection('game_sessions').add({
        'userId': userId,
        'gameType': gameType,
        'categoryId': categoryId,
        'status': 'active',
        'score': 0,
        'correctAnswers': 0,
        'wrongAnswers': 0,
        'questionsAnswered': 0,
        'metadata': metadata ?? {},
        'startedAt': FieldValue.serverTimestamp(),
        'lastUpdated': FieldValue.serverTimestamp(),
      });

      return sessionRef.id;
    } catch (e) {
      debugPrint('Error starting game session: $e');
      throw Exception('Failed to start game session: $e');
    }
  }

  /// تحديث جلسة اللعبة
  /// Update game session
  Future<void> updateGameSession({
    required String sessionId,
    int? score,
    int? correctAnswers,
    int? wrongAnswers,
    int? questionsAnswered,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final updateData = <String, dynamic>{
        'lastUpdated': FieldValue.serverTimestamp(),
      };

      if (score != null) updateData['score'] = score;
      if (correctAnswers != null) updateData['correctAnswers'] = correctAnswers;
      if (wrongAnswers != null) updateData['wrongAnswers'] = wrongAnswers;
      if (questionsAnswered != null) updateData['questionsAnswered'] = questionsAnswered;
      if (metadata != null) updateData['metadata'] = metadata;

      await _firestore.collection('game_sessions').doc(sessionId).update(updateData);
    } catch (e) {
      debugPrint('Error updating game session: $e');
      throw Exception('Failed to update game session: $e');
    }
  }

  /// إنهاء جلسة اللعبة
  /// End game session
  Future<void> endGameSession({
    required String sessionId,
    required String status, // 'completed', 'abandoned', 'timeout'
    int? finalScore,
  }) async {
    try {
      await _firestore.collection('game_sessions').doc(sessionId).update({
        'status': status,
        'score': finalScore,
        'endedAt': FieldValue.serverTimestamp(),
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error ending game session: $e');
      throw Exception('Failed to end game session: $e');
    }
  }

  /// حفظ نتيجة اللعبة في سجل المستخدم
  /// Save game result to user's history
  Future<void> saveGameResult({
    required String gameType,
    required String categoryId,
    required int score,
    required int correctAnswers,
    required int wrongAnswers,
    required int totalQuestions,
    Map<String, dynamic>? additionalData,
  }) async {
    if (!isAuthenticated) {
      throw Exception('User must be authenticated to save game results');
    }

    try {
      // حفظ في سجل الألعاب
      await _firestore.collection('users').doc(userId).collection('game_history').add({
        'gameType': gameType,
        'categoryId': categoryId,
        'score': score,
        'correctAnswers': correctAnswers,
        'wrongAnswers': wrongAnswers,
        'totalQuestions': totalQuestions,
        'accuracy': totalQuestions > 0 ? (correctAnswers / totalQuestions * 100).round() : 0,
        'additionalData': additionalData ?? {},
        'playedAt': FieldValue.serverTimestamp(),
      });

      // تحديث إحصائيات المستخدم
      await _updateUserGameStats(
        gameType: gameType,
        score: score,
        correctAnswers: correctAnswers,
        wrongAnswers: wrongAnswers,
      );
    } catch (e) {
      debugPrint('Error saving game result: $e');
      throw Exception('Failed to save game result: $e');
    }
  }

  /// تحديث إحصائيات المستخدم
  /// Update user game statistics
  Future<void> _updateUserGameStats({
    required String gameType,
    required int score,
    required int correctAnswers,
    required int wrongAnswers,
  }) async {
    try {
      await _firestore.collection('users').doc(userId).set({
        'gameStats.$gameType.totalGames': FieldValue.increment(1),
        'gameStats.$gameType.totalScore': FieldValue.increment(score),
        'gameStats.$gameType.totalCorrect': FieldValue.increment(correctAnswers),
        'gameStats.$gameType.totalWrong': FieldValue.increment(wrongAnswers),
        'gameStats.$gameType.lastPlayedAt': FieldValue.serverTimestamp(),
        'gameStats.$gameType.highScore': FieldValue.arrayUnion([score]),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error updating user game stats: $e');
    }
  }

  /// الحصول على أفضل نتيجة للمستخدم
  /// Get user's high score
  Future<int> getHighScore({required String gameType}) async {
    if (!isAuthenticated) return 0;

    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        final highScores = data['gameStats']?[gameType]?['highScore'] as List<dynamic>?;
        if (highScores != null && highScores.isNotEmpty) {
          return highScores.map((e) => e as int).reduce((a, b) => a > b ? a : b);
        }
      }
    } catch (e) {
      debugPrint('Error getting high score: $e');
    }

    return 0;
  }

  /// الحصول على قائمة المتصدرين
  /// Get leaderboard
  Future<List<Map<String, dynamic>>> getLeaderboard({
    required String gameType,
    int limit = 10,
  }) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('gameStats.$gameType.totalGames', isGreaterThan: 0)
          .orderBy('gameStats.$gameType.totalScore', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'userId': doc.id,
          'username': data['username'] ?? data['displayName'] ?? 'Anonymous',
          'avatar': data['avatar'],
          'totalScore': data['gameStats'][gameType]['totalScore'] ?? 0,
          'totalGames': data['gameStats'][gameType]['totalGames'] ?? 0,
          'highScore': _calculateHighScore(data['gameStats'][gameType]['highScore']),
        };
      }).toList();
    } catch (e) {
      debugPrint('Error getting leaderboard: $e');
      return [];
    }
  }

  /// حساب أعلى نتيجة من القائمة
  /// Calculate high score from list
  int _calculateHighScore(dynamic highScores) {
    if (highScores == null) return 0;
    if (highScores is List && highScores.isNotEmpty) {
      return highScores.map((e) => e as int).reduce((a, b) => a > b ? a : b);
    }
    return 0;
  }

  /// الحصول على سجل ألعاب المستخدم
  /// Get user's game history
  Future<List<Map<String, dynamic>>> getUserGameHistory({
    required String gameType,
    int limit = 20,
  }) async {
    if (!isAuthenticated) return [];

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('game_history')
          .where('gameType', isEqualTo: gameType)
          .orderBy('playedAt', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs.map((doc) => doc.data()).toList();
    } catch (e) {
      debugPrint('Error getting user game history: $e');
      return [];
    }
  }

  /// الحصول على إحصائيات المستخدم الشاملة
  /// Get comprehensive user statistics
  Future<Map<String, dynamic>> getUserStats() async {
    if (!isAuthenticated) return {};

    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return data['gameStats'] ?? {};
      }
    } catch (e) {
      debugPrint('Error getting user stats: $e');
    }

    return {};
  }

  /// استماع للتغييرات في المتصدرين بشكل مباشر
  /// Stream for real-time leaderboard updates
  Stream<List<Map<String, dynamic>>> leaderboardStream({
    required String gameType,
    int limit = 10,
  }) {
    return _firestore
        .collection('users')
        .where('gameStats.$gameType.totalGames', isGreaterThan: 0)
        .orderBy('gameStats.$gameType.totalScore', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'userId': doc.id,
          'username': data['username'] ?? data['displayName'] ?? 'Anonymous',
          'avatar': data['avatar'],
          'totalScore': data['gameStats'][gameType]['totalScore'] ?? 0,
          'totalGames': data['gameStats'][gameType]['totalGames'] ?? 0,
          'highScore': _calculateHighScore(data['gameStats'][gameType]['highScore']),
        };
      }).toList();
    });
  }

  /// حذف سجل ألعاب قديم
  /// Delete old game history
  Future<void> cleanupOldGameHistory({int daysToKeep = 30}) async {
    if (!isAuthenticated) return;

    try {
      final cutoffDate = DateTime.now().subtract(Duration(days: daysToKeep));
      final snapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('game_history')
          .where('playedAt', isLessThan: cutoffDate)
          .get();

      for (var doc in snapshot.docs) {
        await doc.reference.delete();
      }

      debugPrint('Cleaned up ${snapshot.docs.length} old game records');
    } catch (e) {
      debugPrint('Error cleaning up game history: $e');
    }
  }

  /// إعادة تعيين إحصائيات اللعبة (للاختبار أو إعادة البدء)
  /// Reset game statistics (for testing or restart)
  Future<void> resetGameStats({required String gameType}) async {
    if (!isAuthenticated) return;

    try {
      await _firestore.collection('users').doc(userId).update({
        'gameStats.$gameType': FieldValue.delete(),
      });
    } catch (e) {
      debugPrint('Error resetting game stats: $e');
      throw Exception('Failed to reset game stats: $e');
    }
  }
}
