import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class RoyalXoOnline {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  static const String _collectionName = 'royal_xo_rooms';

  /// إنشاء غرفة لعب جديدة
  Future<String?> createRoom({
    int entryCost = 0,
    String currency = 'points',
    bool isPublic = true,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final roomRef = await _db.collection(_collectionName).add({
        'hostId': user.uid,
        'hostName': user.displayName ?? 'الملك',
        'hostPhoto': user.photoURL,
        'guestId': null,
        'guestName': null,
        'guestPhoto': null,
        'status': 'waiting',
        'board': List.filled(9, ''),
        'currentPlayer': 'X',
        'winner': null,
        'entryCost': entryCost,
        'currency': currency,
        'isPublic': isPublic,
        'createdAt': FieldValue.serverTimestamp(),
        'lastUpdate': FieldValue.serverTimestamp(),
        'isRoyal': true,
        'expiresAt': DateTime.now().add(const Duration(minutes: 5)).toIso8601String(), // انتهاء صلاحية بعد 5 دقائق
      });

      return roomRef.id;
    } catch (e) {
      debugPrint('RoyalXoOnline: Error creating room: $e');
      return null;
    }
  }

  /// البحث عن غرفة عشوائية للانضمام إليها (Matchmaking)
  Future<String?> findMatch({int entryCost = 0, String currency = 'points'}) async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      // تنظيف الغرف المنتهية قبل البحث
      await _cleanupExpiredRooms();

        final query = await _db
          .collection(_collectionName)
          .where('status', isEqualTo: 'waiting')
            .limit(50)
          .get();

      final sortedDocs = [...query.docs]
          .where((doc) {
            final data = doc.data();
            return data['isPublic'] == true &&
                data['entryCost'] == entryCost &&
                data['currency'] == currency &&
                data['hostId'] != user.uid;
          })
          .toList()
        ..sort((left, right) {
          final leftTime = left.data()['createdAt'];
          final rightTime = right.data()['createdAt'];
          if (leftTime is Timestamp && rightTime is Timestamp) {
            return leftTime.compareTo(rightTime);
          }
          return 0;
        });
        QueryDocumentSnapshot<Map<String, dynamic>>? availableRoom;
      for (final doc in sortedDocs) {
          availableRoom = doc;
          break;
        }
        if (availableRoom == null) return null;
      
      // التحقق من أن الغرفة لم تنته صلاحيتها
      final roomData = availableRoom.data();
      final expiresAt = roomData['expiresAt'] as String?;
      if (expiresAt != null && DateTime.parse(expiresAt).isBefore(DateTime.now())) {
        // الغرفة منتهية، حذفها
        await availableRoom.reference.delete();
        return null;
      }
      
      return availableRoom.id;
    } catch (e) {
      debugPrint('RoyalXoOnline: Error finding match: $e');
      return null;
    }
  }

  /// الانضمام لغرفة لعب موجودة بشكل آمن (Transaction)
  Future<bool> joinRoom(String roomId) async {
    final user = _auth.currentUser;
    if (user == null) return false;

    try {
      final roomRef = _db.collection(_collectionName).doc(roomId);

      return await _db.runTransaction((transaction) async {
        final roomDoc = await transaction.get(roomRef);
        if (!roomDoc.exists) return false;

        final data = roomDoc.data() as Map<String, dynamic>;
        
        // التحقق من حالة الغرفة
        if (data['status'] != 'waiting') return false;
        if (data['hostId'] == user.uid) return false; // لا يمكن الانضمام لغرفتك الخاصة
        
        // التحقق من أن الغرفة لم تنته صلاحيتها
        final expiresAt = data['expiresAt'] as String?;
        if (expiresAt != null && DateTime.parse(expiresAt).isBefore(DateTime.now())) {
          return false;
        }

        transaction.update(roomRef, {
          'guestId': user.uid,
          'guestName': user.displayName ?? 'الضيف الملكي',
          'guestPhoto': user.photoURL,
          'status': 'playing',
          'lastUpdate': FieldValue.serverTimestamp(),
        });
        
        return true;
      });
    } catch (e) {
      debugPrint('RoyalXoOnline: Error joining room: $e');
      return false;
    }
  }

  /// الاستماع لتغييرات الغرفة
  Stream<DocumentSnapshot> listenToRoom(String roomId) {
    return _db.collection(_collectionName).doc(roomId).snapshots();
  }

  /// إرسال حركة
  Future<bool> makeMove(String roomId, int row, int col, String player) async {
    try {
      final roomRef = _db.collection(_collectionName).doc(roomId);
      final int index = row * 3 + col;
      
      return await _db.runTransaction((transaction) async {
        final roomDoc = await transaction.get(roomRef);
        if (!roomDoc.exists) return false;

        final roomData = roomDoc.data() as Map<String, dynamic>;
        final boardList = List<String>.from(roomData['board']);

        // التحقق من صحة الحركة
        if (boardList[index].isNotEmpty) return false;
        if (roomData['currentPlayer'] != player) return false;
        if (roomData['status'] != 'playing') return false;

        // تحديث اللوحة
        boardList[index] = player;

        // فحص الفوز أو التعادل
        String? winner = _checkWinner(boardList);
        String status = 'playing';
        if (winner != null) {
          status = 'finished';
        } else if (_checkDraw(boardList)) {
          status = 'finished';
          winner = 'draw';
        }

        // تحديث الغرفة
        transaction.update(roomRef, {
          'board': boardList,
          'currentPlayer': player == 'X' ? 'O' : 'X',
          'winner': winner,
          'status': status,
          'lastUpdate': FieldValue.serverTimestamp(),
        });
        return true;
      });
    } catch (e) {
      debugPrint('RoyalXoOnline: Error making move: $e');
      return false;
    }
  }

  String? _checkWinner(List<String> board) {
    const winningCombinations = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8], // Rows
      [0, 3, 6], [1, 4, 7], [2, 5, 8], // Cols
      [0, 4, 8], [2, 4, 6]             // Diagonals
    ];

    for (var combo in winningCombinations) {
      if (board[combo[0]].isNotEmpty &&
          board[combo[0]] == board[combo[1]] &&
          board[combo[0]] == board[combo[2]]) {
        return board[combo[0]];
      }
    }
    return null;
  }

  bool _checkDraw(List<String> board) {
    return board.every((cell) => cell.isNotEmpty);
  }

  /// تنظيف الغرف المنتهية صلاحيتها
  Future<void> _cleanupExpiredRooms() async {
    try {
      final expiredRooms = await _db
          .collection(_collectionName)
          .where('status', isEqualTo: 'waiting')
          .where('expiresAt', isLessThan: DateTime.now().toIso8601String())
          .get();

      for (var doc in expiredRooms.docs) {
        await doc.reference.delete();
        debugPrint('RoyalXoOnline: Deleted expired room ${doc.id}');
      }
    } catch (e) {
      debugPrint('RoyalXoOnline: Error cleaning expired rooms: $e');
    }
  }

  /// مغادرة الغرفة أو إغلاقها
  Future<void> leaveRoom(String roomId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      final roomRef = _db.collection(_collectionName).doc(roomId);
      final roomDoc = await roomRef.get();

      if (roomDoc.exists) {
        final data = roomDoc.data() as Map<String, dynamic>;
        
        // التحقق من انتهاء صلاحية الغرفة
        final expiresAt = data['expiresAt'] as String?;
        if (expiresAt != null && DateTime.parse(expiresAt).isBefore(DateTime.now())) {
          // الغرفة منتهية، حذفها
          await roomRef.delete();
          return;
        }
        
        if (data['hostId'] == user.uid) {
          // المضيف غادر - إذا لم تبدأ اللعبة نحذف الغرفة، إذا بدأت نعتبره خسارة
          if (data['status'] == 'waiting') {
            await roomRef.delete();
          } else if (data['status'] == 'playing') {
            await roomRef.update({
              'status': 'finished',
              'winner': 'O', // المضيف (X) غادر، الضيف (O) فاز
              'lastUpdate': FieldValue.serverTimestamp(),
            });
          }
        } else if (data['guestId'] == user.uid) {
          // الضيف غادر
          if (data['status'] == 'playing') {
            await roomRef.update({
              'status': 'finished',
              'winner': 'X', // الضيف (O) غادر، المضيف (X) فاز
              'lastUpdate': FieldValue.serverTimestamp(),
            });
          }
        }
      }
    } catch (e) {
      debugPrint('RoyalXoOnline: Error leaving room: $e');
    }
  }
}



