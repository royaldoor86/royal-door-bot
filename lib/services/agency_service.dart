import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/agency_model.dart';

class AgencyService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  /// 🏢 Support Leader: Get activity report
  Future<Map<String, dynamic>> getMonthlyReport(String agencyId) async {
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(now.year, now.month, 1);

    final supportQuery = await _db
        .collection('guild_support_logs')
        .where('guildId', isEqualTo: agencyId)
        .where('createdAt', isGreaterThanOrEqualTo: firstDayOfMonth)
        .get();

    int totalGems = 0;
    int totalStars = 0;
    int supportCount = supportQuery.docs.length;

    for (var doc in supportQuery.docs) {
      final data = doc.data();
      if (data['currency'] == 'points') {
        totalGems += (data['amount'] as num? ?? 0).toInt();
      } else if (data['currency'] == 'stars' || data['currency'] == 'stars') {
        totalStars += (data['amount'] as num? ?? 0).toInt();
      }
    }

    return {
      'totalGems': totalGems,
      'totalStars': totalStars,
      'count': supportCount,
      'month': now.month,
      'year': now.year,
    };
  }

  /// 👑 Royal Council: Establish a new Royal Support Guild
  Future<void> createAgencyByShortId({
    required String targetShortId,
    required String agencyName,
    required String logoUrl,
    required AgencyType type,
  }) async {
    final userQuery = await _db
        .collection('users')
        .where('shortId', isEqualTo: targetShortId.toUpperCase())
        .limit(1)
        .get();

    if (userQuery.docs.isEmpty) throw 'لم يتم العثور على عضو بهذا الـ ID';

    final userDoc = userQuery.docs.first;
    final targetUid = userDoc.id;
    final userData = userDoc.data();

    if (userData['isAgent'] == true) throw 'هذا العضو هو قائد بيت دعم بالفعل';

    final guildRef = _db.collection('agencies').doc();

    await _db.runTransaction((tx) async {
      tx.set(guildRef, {
        'ownerId': targetUid,
        'ownerName': userData['displayName'] ?? 'قائد ملكي',
        'name': agencyName,
        'logoUrl': logoUrl,
        'type': type == AgencyType.reseller
            ? 'official_support'
            : 'community_hosting',
        'balance': 0,
        'agencyStars': 0,
        'memberCount': 0,
        'isActive': true,
        'isCompliant': true, // وسم الامتثال لسياسات المتجر
        'createdAt': FieldValue.serverTimestamp(),
      });

      tx.update(userDoc.reference, {
        'isAgent': true,
        'agencyId': guildRef.id,
        'agencyType': type == AgencyType.reseller
            ? 'official_support'
            : 'community_hosting',
      });
    });
  }

  /// 👑 Admin: Charge an agent's star balance
  Future<void> chargeAgentStars(String agencyId, int amount) async {
    await _db.collection('agencies').doc(agencyId).update({
      'agencyStars': FieldValue.increment(amount),
      'agencyCoins': FieldValue.increment(amount),
    });

    await _db.collection('agent_transactions').add({
      'agencyId': agencyId,
      'type': 'charge_stars',
      'amount': amount,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// 🏢 Leader: Provide stars support to a member
  Future<void> transferCoinsToUser(String targetShortId, int amount) async {
    final callable = _functions.httpsCallable('agencyTransfer');
    await callable.call({
      'targetShortId': targetShortId,
      'amount': amount,
      'currency': 'stars',
    });
  }

  /// 👑 Admin: Update agency details
  Future<void> updateAgency(String agencyId, Map<String, dynamic> data) async {
    await _db.collection('agencies').doc(agencyId).update(data);
  }

  /// 👑 Admin: Toggle agency active status
  Future<void> toggleAgencyStatus(String agencyId, bool isActive) async {
    await _db
        .collection('agencies')
        .doc(agencyId)
        .update({'isActive': isActive});
  }

  /// 👑 Admin: Delete an agency
  Future<void> deleteAgency(String agencyId, String ownerId) async {
    await _db.runTransaction((tx) async {
      tx.delete(_db.collection('agencies').doc(agencyId));
      tx.update(_db.collection('users').doc(ownerId), {
        'isAgent': false,
        'agencyId': null,
        'agencyType': null,
      });
    });
  }

  /// 👑 Admin: Charge an agent's balance (Points)
  Future<void> chargeAgentBalance(String agencyId, int amount) async {
    await _db.collection('agencies').doc(agencyId).update({
      'balance': FieldValue.increment(amount),
    });

    // Log the transaction
    await _db.collection('agent_transactions').add({
      'agencyId': agencyId,
      'type': 'charge',
      'amount': amount,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// 🏢 Agent: Transfer points to a user (For Reseller Agents)
  Future<void> transferGemsToUser(String targetShortId, int amount) async {
    final callable = _functions.httpsCallable('agencyTransfer');
    await callable.call({
      'targetShortId': targetShortId,
      'amount': amount,
      'currency': 'points',
    });
  }

  /// 🏢 Agent: Add member to hosting agency
  Future<void> addMemberToAgency(String userShortId) async {
    final agentUid = _auth.currentUser?.uid;
    final agentDoc = await _db.collection('users').doc(agentUid).get();
    final String? agencyId = agentDoc.data()?['agencyId'];

    final userQuery = await _db
        .collection('users')
        .where('shortId', isEqualTo: userShortId.toUpperCase())
        .limit(1)
        .get();
    if (userQuery.docs.isEmpty) throw 'المستخدم غير موجود';
    final userDoc = userQuery.docs.first;

    if (userDoc.data()['agencyId'] != null) {
      throw 'هذا المستخدم منضم لوكالة أخرى بالفعل';
    }

    await _db.runTransaction((tx) async {
      tx.update(userDoc.reference, {'agencyId': agencyId});
      tx.update(_db.collection('agencies').doc(agencyId),
          {'memberCount': FieldValue.increment(1)});

      tx.set(
          _db
              .collection('agencies')
              .doc(agencyId)
              .collection('members')
              .doc(userDoc.id),
          {
            'uid': userDoc.id,
            'joinedAt': FieldValue.serverTimestamp(),
          });
    });
  }

  /// Get current user's agency data
  Stream<AgencyModel?> watchMyAgency() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(null);

    return _db
        .collection('agencies')
        .where('ownerId', isEqualTo: uid)
        .limit(1)
        .snapshots()
        .map((snap) {
      if (snap.docs.isEmpty) return null;
      return AgencyModel.fromFirestore(
          snap.docs.first as DocumentSnapshot<Map<String, dynamic>>);
    });
  }
}
