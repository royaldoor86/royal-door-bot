import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../services/notifications_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({super.key});

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color primaryDark = const Color(0xFF0A1F1C);
  final Color royalRed = const Color(0xFFE53935);
  final Color accentGold = const Color(0xFFC5A059);
  String _filterType = 'الكل';

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: primaryDark,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('مركز الرقابة والسيادة ⚖️',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          centerTitle: true,
        ),
        body: Column(
          children: [
            _buildQuickStats(),
            _buildFilterTabs(),
            Expanded(
              child: _filterType == 'المحظورون'
                  ? _buildBannedUsersList()
                  : StableStreamBuilder<QuerySnapshot>(
                      stream: _db
                          .collection('reports')
                          .orderBy('createdAt', descending: true)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                              child: CircularProgressIndicator(
                                  color: Colors.amber));
                        }
                        var docs = snapshot.data?.docs ?? [];
                        if (_filterType != 'الكل') {
                          docs = docs
                              .where((d) =>
                                  (d.data() as Map)['type'] == _filterType)
                              .toList();
                        }
                        if (docs.isEmpty) return _buildEmptyState();
                        return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.15, spacing: 10),
                          padding: const EdgeInsets.all(16),
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final data =
                                docs[index].data() as Map<String, dynamic>;
                            return _buildReportCard(docs[index].id, data);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickStats() {
    return StableStreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('reports')
          .where('status', isEqualTo: 'new')
          .snapshots(),
      builder: (context, snapshot) {
        int newReports = snapshot.data?.docs.length ?? 0;
        return StableStreamBuilder<QuerySnapshot>(
          stream: _db
              .collection('users')
              .where('isBanned', isEqualTo: true)
              .snapshots(),
          builder: (context, bannedSnapshot) {
            int bannedUsers = bannedSnapshot.data?.docs.length ?? 0;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                        color: royalRed.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border:
                            Border.all(color: royalRed.withValues(alpha: 0.3))),
                    child: Text('بلاغات لم تُعالج: $newReports 🚩',
                        style: TextStyle(
                            color: royalRed, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: Colors.orange.withValues(alpha: 0.3))),
                    child: Text('المحظورون: $bannedUsers 🚫',
                        style: const TextStyle(
                            color: Colors.orange, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFilterTabs() {
    final types = ['الكل', 'مستخدم', 'غرفة', 'منشور', 'المحظورون'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: types
            .map((t) => Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(t),
                    selected: _filterType == t,
                    onSelected: (v) => setState(() => _filterType = t),
                    selectedColor: accentGold,
                    labelStyle: TextStyle(
                        color:
                            _filterType == t ? Colors.black : Colors.white70),
                    backgroundColor: Colors.white.withValues(alpha: 0.05),
                  ),
                ))
            .toList(),
      ),
    );
  }

  Widget _buildReportCard(String docId, Map<String, dynamic> data) {
    final String status = data['status'] ?? 'new';
    final Color statusColor = status == 'new'
        ? Colors.red
        : (status == 'pending' ? Colors.orange : Colors.green);
    final String statusText = status == 'new'
        ? 'جديد 🔴'
        : (status == 'pending' ? 'قيد المراجعة 🟡' : 'مكتمل 🟢');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Text(statusText,
                    style: TextStyle(
                        color: statusColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.delete_outline,
                    color: Colors.white24, size: 16),
                onPressed: () =>
                    _db.collection('reports').doc(docId).delete(),
              ),
            ],
          ),
          Row(
            children: [
              CircleAvatar(
                  radius: 14,
                  backgroundColor: accentGold.withValues(alpha: 0.1),
                  child: Icon(_getIconForType(data['type']),
                      color: accentGold, size: 16)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    'البلاغ عن ${data['type'] ?? 'هدف'}: ${data['targetName']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 11)),
              ),
            ],
          ),
          Text('المبلّغ: ${data['reporterName']}',
              style: const TextStyle(color: Colors.white38, fontSize: 10)),
          const SizedBox(height: 4),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📌 ${data['reason']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 10)),
                  if (data['description'] != null)
                    Text('📝 ${data['description']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 9)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _buildCompactActionBtn('حظر', Icons.block, royalRed,
                  () async {
                await _markReportStatus(docId, 'pending');
                await _banUser(data['targetId'], data['targetName']);
                await _markReportStatus(docId, 'resolved');
              }),
              _buildCompactActionBtn('كتم', Icons.mic_off, Colors.orange,
                  () async {
                await _markReportStatus(docId, 'resolved');
                await _muteUser(data['targetId'], data['targetName']);
              }),
              _buildCompactActionBtn('تحذير', Icons.warning_amber, Colors.blue,
                  () async {
                await _markReportStatus(docId, 'resolved');
                await _warnUser(data['targetId'], data['targetName']);
              }),
              _buildCompactActionBtn('تجاهل', Icons.done_all, Colors.white24,
                  () async {
                await _markReportStatus(docId, 'resolved');
                await _ignoreReport(docId, data['reporterId']);
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactActionBtn(
      String label, IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.2))),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 12),
            const SizedBox(width: 3),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 9, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBtn(
      String label, IconData icon, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.2))),
          child: Column(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      color: color, fontSize: 9, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getIconForType(String? type) {
    switch (type) {
      case 'غرفة':
        return Icons.meeting_room;
      case 'منشور':
        return Icons.post_add;
      default:
        return Icons.person;
    }
  }

  Future<void> _markReportStatus(String docId, String status) async {
    await _db.collection('reports').doc(docId).update({
      'status': status,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _muteUser(String uid, String name) async {
    await _db.collection('users').doc(uid).update({'isMuted': true});
    await NotificationsService.notifyRoyalGrant(
      userId: uid,
      title: 'إجراء إداري من الديوان الملكي 🔇',
      body: 'تم كتم صوتك من قبل إدارة الديوان الملكي بسبب بلاغات.',
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تم كتم صوت $name نجاح 🤐')));
    }
  }

  Future<void> _warnUser(String uid, String name) async {
    _sendInAppNotification(uid, 'تحذير ملكي أخير ⚠️',
        'لقد تم رصد مخالفة في سلوكك. تكرار المخالفة سيؤدي للحظر النهائي.');
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تم إرسال تحذير لـ $name ⚠️')));
    }
  }

  Future<void> _banUser(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('تأكيد الحظر الملكي'),
        content: Text(
            'هل أنت متأكد من حظر $name نهائياً؟ لن يتمكن من دخول التطبيق أبداً.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حظر الآن')),
        ],
      ),
    );
    if (confirm == true) {
      await _db
          .collection('users')
          .doc(uid)
          .update({'isBanned': true, 'isActive': false});
      NotificationsService.sendPushNotification({
        'targetUid': uid,
        'title': 'تنبيه إداري عاجل 🚫',
        'body': 'لقد تم حظر حسابك نهائياً من رويال دور لمخالفة القوانين.',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم نفي المستخدم من المملكة بنجاح 🚫')));
      }
    }
  }

  Future<void> _ignoreReport(String docId, String reporterId) async {
    await _db.collection('reports').doc(docId).delete();
    _sendInAppNotification(reporterId, 'تحديث البلاغ ⚠️',
        'تمت مراجعة بلاغك وتبيّن أنه غير دقيق. يرجى تحري الدقة مستقبلاً.');
  }

  void _sendInAppNotification(String userId, String title, String body) {
    NotificationsService.notifyRoyalGrant(
      userId: userId,
      title: title,
      body: body,
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_user_rounded,
              size: 80, color: accentGold.withValues(alpha: 0.1)),
          const SizedBox(height: 16),
          const Text('المملكة آمنة حالياً، لا توجد بلاغات',
              style: TextStyle(color: Colors.white24, fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildBannedUsersList() {
    return StableStreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('users')
          .where('isBanned', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }
        var docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.verified_user_rounded,
                    size: 80, color: accentGold.withValues(alpha: 0.1)),
                const SizedBox(height: 16),
                const Text('لا يوجد مستخدمون محظورون حالياً',
                    style: TextStyle(color: Colors.white24, fontSize: 16)),
              ],
            ),
          );
        }
        return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.0, spacing: 10),
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            return _buildBannedUserCard(docs[index].id, data);
          },
        );
      },
    );
  }

  Widget _buildBannedUserCard(String docId, Map<String, dynamic> data) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: const Text('محظور 🚫',
                    style: TextStyle(
                        color: Colors.orange,
                        fontSize: 9,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              CircleAvatar(
                  radius: 16,
                  backgroundColor: accentGold.withValues(alpha: 0.1),
                  child: Icon(Icons.person,
                      color: accentGold, size: 18)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(data['name'] ?? 'مستخدم',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                    Text('الآيدي: ${data['royalId'] ?? docId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 9)),
                  ],
                ),
              ),
            ],
          ),
          const Spacer(),
          if (data['email'] != null)
            Text('📧 ${data['email']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 10)),
          if (data['phoneNumber'] != null)
            Text('📱 ${data['phoneNumber']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white38, fontSize: 9)),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildCompactActionBtn('فك الحظر', Icons.lock_open, Colors.green,
                  () => _unbanUser(docId, data['name'] ?? 'مستخدم')),
              const SizedBox(width: 4),
              _buildCompactActionBtn('حذف', Icons.delete_forever, Colors.red,
                  () => _deleteUser(docId, data['name'] ?? 'مستخدم')),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _unbanUser(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('تأكيد فك الحظر'),
        content: Text('هل أنت متأكد من فك حظر $name؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('فك الحظر الآن')),
        ],
      ),
    );
    if (confirm == true) {
      await _db
          .collection('users')
          .doc(uid)
          .update({'isBanned': false, 'isActive': true});
      NotificationsService.sendPushNotification({
        'targetUid': uid,
        'title': 'تم رفع الحظر ✅',
        'body': 'تم رفع الحظر عن حسابك في رويال دور. يمكنك الدخول الآن.',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم رفع الحظر بنجاح ✅')));
      }
    }
  }

  Future<void> _deleteUser(String uid, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('تأكيد حذف الحساب'),
        content: Text(
            'هل أنت متأكد من حذف حساب $name نهائياً؟ هذه العملية لا رجعة فيها.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حذف نهائي')),
        ],
      ),
    );
    if (confirm == true) {
      await _db.collection('users').doc(uid).delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حذف الحساب بنجاح 🗑️')));
      }
    }
  }
}
