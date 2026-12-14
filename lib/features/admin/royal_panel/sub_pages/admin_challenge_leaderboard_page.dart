import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';

class AdminChallengeLeaderboardPage extends StatefulWidget {
  final String challengeId;
  final Map<String, dynamic> challengeData;

  const AdminChallengeLeaderboardPage({
    super.key,
    required this.challengeId,
    required this.challengeData,
  });

  @override
  State<AdminChallengeLeaderboardPage> createState() => _AdminChallengeLeaderboardPageState();
}

class _AdminChallengeLeaderboardPageState extends State<AdminChallengeLeaderboardPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color bgColor = const Color(0xFF0A1F1C);
  final Color goldColor = const Color(0xFFD4AF37);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'لوحة المتصدرين - ${widget.challengeData['title'] ?? 'تحدي'}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _db
            .collection('challenge_participants')
            .where('challengeId', isEqualTo: widget.challengeId)
            .orderBy('progress', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator(color: Colors.white));
          }

          final participants = snapshot.data!.docs;

          if (participants.isEmpty) {
            return const Center(
              child: Text(
                'لا يوجد مشاركين بعد',
                style: TextStyle(color: Colors.white38, fontSize: 16),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: participants.length,
            itemBuilder: (context, index) {
              final participant = participants[index];
              final data = participant.data() as Map<String, dynamic>;
              final progress = data['progress'] ?? 0;
              final userId = data['userId'] ?? '';
              final rank = index + 1;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                color: const Color(0xFF1A242F),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: rank <= 3 ? goldColor : Colors.white24,
                    width: rank <= 3 ? 2 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      // Rank Badge
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _getRankColor(rank),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: _getRankColor(rank).withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            rank.toString(),
                            style: TextStyle(
                              color: rank <= 3 ? Colors.black : Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      // User Info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StreamBuilder<DocumentSnapshot>(
                              stream: _db.collection('users').doc(userId).snapshots(),
                              builder: (context, userSnapshot) {
                                if (!userSnapshot.hasData) {
                                  return const Text(
                                    'جاري التحميل...',
                                    style: TextStyle(color: Colors.white, fontSize: 16),
                                  );
                                }
                                
                                final userData = userSnapshot.data!.data() as Map<String, dynamic>?;
                                final userName = userData?['username'] ?? userData?['displayName'] ?? 'مستخدم';
                                
                                return Text(
                                  userName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'تقدم: $progress%',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Progress Bar
                      SizedBox(
                        width: 100,
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: progress / 100,
                                backgroundColor: Colors.white24,
                                valueColor: AlwaysStoppedAnimation<Color>(goldColor),
                                minHeight: 8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Color _getRankColor(int rank) {
    switch (rank) {
      case 1:
        return const Color(0xFFFFD700); // Gold
      case 2:
        return const Color(0xFFC0C0C0); // Silver
      case 3:
        return const Color(0xFFCD7F32); // Bronze
      default:
        return Colors.white24;
    }
  }
}
