import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/game_invite_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
// import '../games/unity_game_screen.dart'; // Temporarily disabled

/// صفحة دعوات اللعب
/// Game invites page
class GameInvitesPage extends StatefulWidget {
  const GameInvitesPage({super.key});

  @override
  State<GameInvitesPage> createState() => _GameInvitesPageState();
}

class _GameInvitesPageState extends State<GameInvitesPage> {
  final GameInviteService _gameInviteService = GameInviteService();

  @override
  void initState() {
    super.initState();
    // تنظيف الدعوات المنتهية عند فتح الصفحة
    _gameInviteService.cleanupExpiredInvites();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF020617),
        body: const Center(
          child: Text(
            'يرجى تسجيل الدخول',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        title: const Text(
          'دعوات اللعب',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E293B),
        iconTheme: const IconThemeData(color: Colors.amber),
      ),
      body: StableStreamBuilder<List<Map<String, dynamic>>>(
        stream: _gameInviteService.getReceivedInvitesStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.amber),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'حدث خطأ في تحميل الدعوات',
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    snapshot.error.toString(),
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          final invites = snapshot.data ?? [];

          if (invites.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.mail_outline, color: Colors.white24, size: 64),
                  const SizedBox(height: 16),
                  const Text(
                    'لا توجد دعوات حالياً',
                    style: TextStyle(color: Colors.white24, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'انتظر دعوات من أصدقائك للعب!',
                    style: TextStyle(color: Colors.white38, fontSize: 14),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: invites.length,
            separatorBuilder: (context, index) =>
                const Divider(color: Colors.white10, height: 20),
            itemBuilder: (context, index) {
              final invite = invites[index];
              return _InviteCard(invite: invite);
            },
          );
        },
      ),
    );
  }
}

/// بطاقة عرض دعوة واحدة
/// Single invite card widget
class _InviteCard extends StatelessWidget {
  final Map<String, dynamic> invite;
  const _InviteCard({required this.invite});

  @override
  Widget build(BuildContext context) {
    final senderName = invite['senderName'] as String? ?? 'Unknown';
    final senderPhoto = invite['senderPhoto'] as String? ?? '';
    final roomName = invite['roomName'] as String? ?? '';
    final playerCount = invite['playerCount'] as int? ?? 2;
    final rawEntryPoints = invite['entryPoints'];
    final entryPointsLabel = rawEntryPoints is List
        ? rawEntryPoints.join(', ')
        : rawEntryPoints?.toString() ?? 'غير محدد';
    final gameType = invite['gameType'] as String? ?? 'unknown';
    final createdAt = invite['createdAt'];
    final expiresAt = invite['expiresAt'];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E293B).withOpacity(0.6),
            const Color(0xFF0F172A).withOpacity(0.6),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: Colors.amber.withValues(alpha: 0.2), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // المرسل والوقت
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.3), width: 2),
                  ),
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.white10,
                    backgroundImage: senderPhoto.isNotEmpty
                        ? NetworkImage(senderPhoto)
                        : null,
                    child: senderPhoto.isEmpty
                        ? const Icon(Icons.person,
                            color: Colors.white38, size: 28)
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        senderName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.videogame_asset,
                              color: Colors.amber, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            _getGameTypeName(gameType),
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _buildExpiryBadge(expiresAt),
              ],
            ),
            const SizedBox(height: 12),

            // معلومات الغرفة
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // اسم الغرفة
                  Row(
                    children: [
                      const Icon(Icons.home, color: Colors.amber, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'الغرفة: $roomName',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // عدد اللاعبين
                  Row(
                    children: [
                      const Icon(Icons.people, color: Colors.amber, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        'اللاعبون: $playerCount',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // نقاط الدخول
                  Row(
                    children: [
                      const Icon(Icons.location_on,
                          color: Colors.amber, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'نقاط الدخول: $entryPointsLabel',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // وقت الدعوة
                  Row(
                    children: [
                      const Icon(Icons.access_time,
                          color: Colors.amber, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'وقت الدعوة: ${_formatTimestamp(createdAt)}',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // أزرار القبول والرفض
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _rejectInvite(context, invite['id'] as String),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('رفض'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.2)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () =>
                        _acceptInvite(context, invite['id'] as String),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('قبول'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpiryBadge(dynamic expiresAt) {
    if (expiresAt == null) return const SizedBox.shrink();

    final timestamp = expiresAt as Timestamp;
    final expiryDate = timestamp.toDate();
    final now = DateTime.now();
    final remaining = expiryDate.difference(now);

    if (remaining.isNegative) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'منتهية',
          style: TextStyle(color: Colors.red, fontSize: 11),
        ),
      );
    }

    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$minutes:${seconds.toString().padLeft(2, '0')}',
        style: const TextStyle(
            color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }

  String _getGameTypeName(String gameType) {
    switch (gameType.toLowerCase()) {
      case 'royal_xo':
        return 'إكس أو ملكي';
      case 'royal_quest':
        return 'المسيرة الملكية';
      case 'royal_snake':
        return 'Royal Snake';
      case 'lara_card':
        return 'Lara Card';
      case 'ludo_royal':
        return 'Ludo Royal';
      case 'xo_royal':
        return 'XO Royal';
      case 'royal_backgammon':
        return 'Royal Backgammon';
      case 'domino_royal':
        return 'Royal Domino';
      case 'royal_war':
        return 'Royal War';
      case 'royal_mahjong':
        return 'Royal Mahjong';
      case 'royal_pool':
        return 'Royal Pool';
      case 'royal_fruit':
        return 'Royal Fruit';
      default:
        return 'لعبة';
    }
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return 'غير معروف';

    if (timestamp is Timestamp) {
      final date = timestamp.toDate();
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inMinutes < 1) {
        return 'الآن';
      } else if (difference.inMinutes < 60) {
        return 'منذ ${difference.inMinutes} دقيقة';
      } else if (difference.inHours < 24) {
        return 'منذ ${difference.inHours} ساعة';
      } else {
        return '${date.day}/${date.month}/${date.year}';
      }
    }

    return timestamp.toString();
  }

  Future<void> _acceptInvite(BuildContext context, String inviteId) async {
    final gameInviteService = GameInviteService();

    try {
      // 1. جلب بيانات الدعوة
      final inviteDetails = await gameInviteService.getInviteDetails(inviteId);
      if (inviteDetails == null) {
        throw Exception('Invite not found');
      }

      // 2. تحديث status إلى accepted وإرسال بيانات للغرفة
      await gameInviteService.acceptGameInvite(inviteId);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم قبول الدعوة، جارٍ فتح اللعبة والانضمام للغرفة'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل قبول الدعوة: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _rejectInvite(BuildContext context, String inviteId) async {
    final gameInviteService = GameInviteService();

    try {
      await gameInviteService.rejectGameInvite(inviteId);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم رفض الدعوة'),
            backgroundColor: Colors.amber,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل رفض الدعوة: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}
