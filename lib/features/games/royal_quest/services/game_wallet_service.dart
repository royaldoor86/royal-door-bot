import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

class GameWalletService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');

  /// جلب رصيد النقاط
  Future<int> getGemsBalance() async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      debugPrint('User not logged in, returning 0 points');
      return 0;
    }

    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        final points = (data['points'] ?? 0).toInt();
        debugPrint('User points balance: $points');
        return points;
      } else {
        debugPrint('User document does not exist');
      }
    } catch (e) {
      debugPrint('Error getting points balance: $e');
    }
    return 0;
  }

  /// جلب رصيد النجوم
  Future<int> getCoinsBalance() async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      debugPrint('User not logged in, returning 0 stars');
      return 0;
    }

    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        final stars = (data['stars'] ?? 0).toInt();
        debugPrint('User stars balance: $stars');
        return stars;
      } else {
        debugPrint('User document does not exist');
      }
    } catch (e) {
      debugPrint('Error getting stars balance: $e');
    }
    return 0;
  }

  /// خصم من النقاط
  Future<bool> deductGems(int amount) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return false;

    try {
      final response = await _functions
          .httpsCallable('deductRoyalXoEntryFee')
          .call({'currency': 'points', 'amount': amount});
        final data = Map<String, dynamic>.from(response.data as Map);
        return data['success'] == true;
    } catch (e) {
      debugPrint('Error deducting points: $e');
      return false;
    }
  }

  /// خصم من النجوم
  Future<bool> deductCoins(int amount) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return false;

    try {
      final response = await _functions
          .httpsCallable('deductRoyalXoEntryFee')
          .call({'currency': 'stars', 'amount': amount});
        final data = Map<String, dynamic>.from(response.data as Map);
        return data['success'] == true;
    } catch (e) {
      debugPrint('Error deducting stars: $e');
      return false;
    }
  }

  /// إضافة إلى النقاط (عبر Cloud Function بسقف يومي)
  Future<bool> addGems(int amount) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return false;

    try {
      final response = await _functions
          .httpsCallable('awardGameCurrency')
          .call({'currency': 'points', 'amount': amount, 'source': 'quest'});
      final data = Map<String, dynamic>.from(response.data as Map);
      return data['success'] == true;
    } catch (e) {
      debugPrint('Error adding points: $e');
      return false;
    }
  }

  /// إضافة إلى النجوم (عبر Cloud Function بسقف يومي)
  Future<bool> addCoins(int amount) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return false;

    try {
      final response = await _functions
          .httpsCallable('awardGameCurrency')
          .call({'currency': 'stars', 'amount': amount, 'source': 'quest'});
      final data = Map<String, dynamic>.from(response.data as Map);
      return data['success'] == true;
    } catch (e) {
      debugPrint('Error adding stars: $e');
      return false;
    }
  }

  /// لم يعد مستخدماً — تصفير رصيد المستخدم الحقيقي كان خللاً تصميمياً
  Future<bool> resetBalance() async {
    debugPrint('resetBalance is disabled: it would wipe the real user balance');
    return false;
  }
}
