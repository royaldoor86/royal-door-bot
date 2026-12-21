import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'leaderboard_sheet.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class RoomLevelDetailsPage extends StatelessWidget {
  final String roomId;
  const RoomLevelDetailsPage({super.key, required this.roomId});

  String _levelName(int level) {
    if (level >= 40) return 'أسطوري';
    if (level >= 20) return 'ماسي';
    if (level >= 10) return 'ذهبي';
    if (level >= 5) return 'فضي';
    return 'برونزي';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF1A0F08), // ثيم بني داكن ملكي
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.amber),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('مستوى النادي', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.help_outline, color: Colors.amber),
              onPressed: () => _showHelpDialog(context),
            ),
            IconButton(
              icon: const Icon(Icons.emoji_events_outlined, color: Colors.amber),
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => LeaderboardSheet(roomId: roomId),
              ),
            ),
          ],
        ),
        body: StableStreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('rooms').doc(roomId).snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Colors.amber));
            
            final data = snapshot.data!.data() as Map<String, dynamic>? ?? {};
            final int currentExp = data['exp'] ?? 0;
            final int level = data['level'] ?? 1;
            final String roomName = data['name'] ?? 'غرفة رويال';
            final String ownerId = data['ownerId'] ?? roomId;
            final String roomImageUrl = data['roomImage'] ?? ''; // جلب صورة واجهة الغرفة

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  // بطاقة الغرفة (استخدام صورة واجهة الغرفة الحقيقية)
                  _buildUserCard(roomName, ownerId, roomImageUrl),
                  const SizedBox(height: 25),
                  
                  // إجمالي الخبرة
                  const Text('إجمالي خبرة النادي (XP) لهذه الدورة', style: TextStyle(color: Colors.white70, fontSize: 14)),
                  Text('$currentExp XP', style: const TextStyle(color: Colors.amber, fontSize: 32, fontWeight: FontWeight.bold)),
                  Text('الهدف للمستوى التالي: ${level * 10000} XP', style: const TextStyle(color: Colors.white38, fontSize: 10)),
                  
                  const SizedBox(height: 30),
                  
                  // شريط التقدم والمراحل
                  _buildMilestones(currentExp, level),
                  
                  const SizedBox(height: 40),
                  
                  // شعار المستوى الحالي
                  _buildLevelBadge(level, currentExp),
                  
                  const SizedBox(height: 30),
                  
                  // الامتيازات
                  _buildPrivilegesSection(level),
                  
                  const SizedBox(height: 30),
                  
                  // قوانين كسب النقاط
                  _buildPointsRulesSection(),
                  
                  const SizedBox(height: 50),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildUserCard(String name, String id, String imageUrl) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Colors.amber.withValues(alpha: 0.3), Colors.brown.withValues(alpha: 0.5)]),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.5), width: 1),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: imageUrl.isNotEmpty 
              ? SmartNetworkImage(imageUrl, width: 50, height: 50, fit: BoxFit.cover, errorBuilder: (c,e,s) => const Icon(Icons.meeting_room, color: Colors.amber, size: 40))
              : Image.asset('assets/images/room_global.jpg', width: 50, height: 50, fit: BoxFit.cover, errorBuilder: (c,e,s) => const Icon(Icons.meeting_room, color: Colors.amber, size: 40)),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10)),
                  child: Text('ID: $id', style: const TextStyle(color: Colors.amber, fontSize: 10)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMilestones(int exp, int level) {
    final target = level * 10000;
    final progress = target > 0 ? (exp / target).clamp(0.0, 1.0) : 0.0;
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              Container(
                height: 6,
                width: double.infinity,
                decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(3)),
              ),
              Container(
                height: 6,
                width: constraints.maxWidth * progress,
                decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(3)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _milestoneText('3.0M', 'الأسطوري'),
            _milestoneText('1.2M', 'الماسي'),
            _milestoneText('600.0K', 'الذهبي'),
          ],
        ),
      ],
    );
  }

  Widget _milestoneText(String val, String label) {
    return Column(
      children: [
        Text(val, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
        Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10)),
      ],
    );
  }

  Widget _buildLevelBadge(int level, int currentExp) {
    final target = level * 10000;
    final remaining = (target - currentExp).clamp(0, target);
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.shield, size: 100, color: Colors.amber),
            Positioned(
              child: Text('$level', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(_levelName(level), style: const TextStyle(color: Colors.amber, fontSize: 20, fontWeight: FontWeight.bold)),
        Text('متبقي $remaining XP للمستوى التالي', style: const TextStyle(color: Colors.white38, fontSize: 12)),
      ],
    );
  }

  Widget _buildPrivilegesSection(int level) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.auto_awesome, color: Colors.amber, size: 18),
            const SizedBox(width: 10),
            Text('امتيازات ${_levelName(level)}', style: const TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(width: 10),
            const Icon(Icons.auto_awesome, color: Colors.amber, size: 18),
          ],
        ),
        const SizedBox(height: 20),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _privilegeCard('شعار المستوى', 'المستوى ${_levelName(level)}'),
              _privilegeCard('موضوع الغرفة المخصص', '1 مرة/ الأسبوع'),
              _privilegeCard('استدعاء الأعضاء', '1 مرة/ الأسبوع'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _privilegeCard(String title, String sub) {
    return Container(
      width: 120,
      margin: const EdgeInsets.only(left: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          const Icon(Icons.star, color: Colors.amber, size: 30),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 9)),
        ],
      ),
    );
  }

  Widget _buildPointsRulesSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('كيفية كسب خبرة (XP) النادي ⭐', style: TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 15),
          _ruleItem('الدردشة على المايك (كل ساعة)', '5 XP'),
          _ruleItem('إرسال الرسائل (لكل رسالة)', '1 XP'),
          _ruleItem('مشاركة الغرفة والانضمام', '5 XP'),
          _ruleItem('هدايا النقاط (لكل هدية)', '5 XP'),
          _ruleItem('هدايا النجوم (لكل هدية)', '5 XP'),
          _ruleItem('شراء موضوع بالغرفة', '5 XP'),
          _ruleItem('الفوز بالمعركة', '10 XP'),
        ],
      ),
    );
  }

  Widget _ruleItem(String title, String points) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          Text(points, style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF2A1A0A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('كيف يعمل مستوى النادي؟',
            style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center),
        content: const Text(
          'يزداد مستوى الغرفة مع تراكم نقاط الخبرة (XP) من نشاط الأعضاء: الدردشة، الانضمام، الهدايا، والمعارك.\n\nكل مستوى يرفع مكانة الغرفة ويفتح امتيازات إضافية لأعضائها.',
          style: TextStyle(color: Colors.white70, fontSize: 14),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('فهمت', style: TextStyle(color: Colors.amber)),
          ),
        ],
      ),
    );
  }
}
