import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminLevelsMgmtPage extends StatefulWidget {
  const AdminLevelsMgmtPage({super.key});

  @override
  State<AdminLevelsMgmtPage> createState() => _AdminLevelsMgmtPageState();
}

class _AdminLevelsMgmtPageState extends State<AdminLevelsMgmtPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color primaryDark = const Color(0xFF0A1F1C);
  final Color accentGold = const Color(0xFFC5A059);
  final List<int> _levelXpThresholds = const [
    0,
    1000,
    3000,
    7000,
    15000,
    40000,
    100000,
    250000,
    500000,
    1000000,
    2000000,
    4000000,
    8000000,
    15000000,
    30000000,
    50000000,
    80000000,
    120000000,
    200000000,
    350000000,
    500000000,
    750000000,
    1000000000,
    1500000000,
    2000000000,
    3000000000,
    5000000000,
    7500000000,
    10000000000,
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: primaryDark,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('إدارة مراتب الرعية',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          centerTitle: true,
        ),
        body: StableStreamBuilder<QuerySnapshot>(
          stream: _db
              .collection('users')
              .orderBy('userLevel', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                  child: CircularProgressIndicator(color: Colors.amber));
            }
            if (snapshot.hasError) {
              return Center(
                  child: Text('خطأ: ${snapshot.error}',
                      style: const TextStyle(color: Colors.red)));
            }
            final docs = snapshot.data?.docs ?? [];
            debugPrint('عدد المستخدمين المعروضين: ${docs.length}');

            return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.3, spacing: 10),
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final data = docs[index].data() as Map<String, dynamic>;
                final uid = docs[index].id;
                debugPrint('المستخدم ${index + 1}: ${data['name']} (UID: $uid, Level: ${data['userLevel']}, isAdmin: ${data['isAdmin']}, isOwner: ${data['isOwner']})');
                return _buildUserLevelCard(uid, data);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildUserLevelCard(String uid, Map<String, dynamic> data) {
    final currentLevel = ((data['userLevel'] ?? 1) as num)
      .toInt()
      .clamp(1, 30)
      .toInt();
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accentGold.withValues(alpha: 0.1)),
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: accentGold.withValues(alpha: 0.1),
                backgroundImage: (data['profilePic'] != null &&
                        data['profilePic'].toString().isNotEmpty)
                    ? NetworkImage(data['profilePic'])
                    : null,
                child: (data['profilePic'] ?? '').isEmpty
                    ? Icon(Icons.person, color: accentGold)
                    : null,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(data['name'] ?? 'مستخدم ملكي',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12)),
              ),
              Text('ROYAL $currentLevel',
                  style: TextStyle(
                      color: accentGold.withValues(alpha: 0.8),
                      fontSize: 11)),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.keyboard_double_arrow_up_rounded,
                        color: Colors.greenAccent, size: 20),
                    onPressed: () =>
                        _updateUserLevel(uid, currentLevel + 1),
                    tooltip: 'ترفيع ملكي',
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.keyboard_double_arrow_down_rounded,
                        color: Colors.redAccent, size: 20),
                    onPressed: () => _updateUserLevel(
                        uid, currentLevel > 1 ? currentLevel - 1 : 1),
                    tooltip: 'تخفيض الرتبة',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _updateUserLevel(String uid, int newLevel) async {
    try {
      final level = newLevel.clamp(1, 20).toInt();
      final xp = _levelXpThresholds[level - 1];
      debugPrint('تحديث المستوى للمستخدم $uid إلى المستوى $level');
      await _db.collection('users').doc(uid).update({
        'userLevel': level,
        'level': level,
        'royalXP': xp,
        'xp': xp,
        'lastAdminLevelUpdateAt': FieldValue.serverTimestamp(),
      });
      debugPrint('تم تحديث المستوى بنجاح');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث الرتبة الملكية بنجاح ✅')));
    } catch (e) {
      debugPrint('خطأ في تحديث المستوى: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل تحديث الرتبة: $e')));
    }
  }
}
