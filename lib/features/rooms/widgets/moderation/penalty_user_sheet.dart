import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

class PenaltyUserSheet extends StatelessWidget {
  final String roomId;
  final String userId;
  final String userName;

  const PenaltyUserSheet(
      {super.key,
      required this.roomId,
      required this.userId,
      required this.userName});

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;
    return SafeArea(
      child: Container(
        padding: EdgeInsets.fromLTRB(20, 20, 20, bottomPadding + 20),
        decoration: const BoxDecoration(
            color: Color(0xFF1A242F),
            borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Text("تطبيق عقوبة على $userName",
                style: const TextStyle(
                    color: Colors.purpleAccent,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            _penaltyOption(context, "خصم 100 نجوم ⭐", 100, "stars"),
            _penaltyOption(context, "خصم 500 نجوم ⭐", 500, "stars"),
            _penaltyOption(context, "خصم 100 نقطة 🍎", 100, "points"),
          ],
        ),
      ),
    );
  }

  Widget _penaltyOption(
      BuildContext context, String title, int amount, String field) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: const Icon(Icons.stars_rounded, color: Colors.redAccent),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        onTap: () async {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser == null) return;

          try {
            await FirebaseFunctions.instance
                .httpsCallable('applyRoomPenalty')
                .call({
              'roomId': roomId,
              'userId': userId,
              'field': field,
              'amount': amount,
            });

            if (context.mounted) {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم تطبيق العقوبة بنجاح ✅')),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('فشل في تطبيق العقوبة: $e')),
              );
            }
          }
        },
      ),
    );
  }
}
