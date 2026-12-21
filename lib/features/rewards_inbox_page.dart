import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class RewardsInboxPage extends StatelessWidget {
  const RewardsInboxPage({super.key});

  // يعرض بريد المكافآت إشعارات الولاء فقط.
  // نوع 'reward_claimed' مشترك مع مكافآت الدخول والمهام، لذا نميّز إشعارات
  // الولاء بوجود packageId (تفعيل باقة) أو rewardId (هدية يومية) في data.
  static bool _isLoyaltyNotification(Map<String, dynamic> data) {
    final type = data['type'];
    if (type == 'package_finalized' || type == 'loyalty_wallet_reset') {
      return true;
    }
    if (type == 'reward_claimed') {
      final payload = data['data'];
      if (payload is Map) {
        return payload.containsKey('packageId') ||
            payload.containsKey('rewardId') ||
            payload.containsKey('taskId');
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F2027),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text('بريد المكافآت', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontFamily: 'Orbitron')),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: userId == null 
          ? const Center(child: Text("يجب تسجيل الدخول", style: TextStyle(color: Colors.white)))
            : StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('notifications')
                .doc(userId)
                .collection('items')
                  .orderBy('timestamp', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Colors.amber));
                }

                final rewardDocs = (snapshot.data?.docs ?? [])
                  .where((doc) => _isLoyaltyNotification(doc.data()))
                  .toList();

                if (rewardDocs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.mail_outline, size: 80, color: Colors.white.withValues(alpha: 0.1)),
                        const SizedBox(height: 16),
                        const Text("صندوق الوارد فارغ حالياً", style: TextStyle(color: Colors.white54)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(15),
                  itemCount: rewardDocs.length,
                  itemBuilder: (context, index) {
                    final data = rewardDocs[index].data();
                    final time = (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
                    final isRead = data['isRead'] as bool? ?? data['read'] as bool? ?? false;

                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: isRead
                          ? null
                          : () => rewardDocs[index].reference.update({
                                'isRead': true,
                                'read': true,
                              }),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isRead
                              ? Colors.white.withValues(alpha: 0.025)
                              : Colors.amber.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: isRead ? Colors.white10 : Colors.amberAccent,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _getIconForType(data['type']),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(data['title'] ?? 'تنبيه ملكي', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                  const SizedBox(height: 5),
                                  Text(data['message'] ?? data['body'] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                  const SizedBox(height: 8),
                                  Text(DateFormat('yyyy/MM/dd HH:mm').format(time), style: const TextStyle(color: Colors.white24, fontSize: 10, fontFamily: 'Orbitron')),
                                ],
                              ),
                            ),
                            if (!isRead)
                              const Padding(
                                padding: EdgeInsets.only(top: 5),
                                child: Icon(Icons.mark_email_unread,
                                    color: Colors.amberAccent, size: 17),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
      ),
    );
  }

  Widget _getIconForType(String? type) {
    IconData icon;
    Color color;
    switch (type) {
      case 'achievement_unlocked':
        icon = Icons.emoji_events; color = Colors.amber;
        break;
      case 'gift_received':
        icon = Icons.card_giftcard; color = Colors.pinkAccent;
        break;
      case 'package_finalized':
        icon = Icons.stars; color = Colors.amber;
        break;
      case 'reward_claimed':
        icon = Icons.workspace_premium; color = Colors.lightGreenAccent;
        break;
      case 'loyalty_wallet_reset':
        icon = Icons.restart_alt_rounded; color = Colors.orangeAccent;
        break;
      default:
        icon = Icons.notifications; color = Colors.white54;
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
