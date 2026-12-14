import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../app_theme.dart';
import '../services/firestore_service.dart';

class BlockListPage extends StatefulWidget {
  const BlockListPage({super.key});

  @override
  State<BlockListPage> createState() => _BlockListPageState();
}

class _BlockListPageState extends State<BlockListPage> {
  final FirestoreService _firestoreService = FirestoreService();
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  late Future<List<Map<String, dynamic>>> _blockedUsersFuture;

  @override
  void initState() {
    super.initState();
    _blockedUsersFuture = _loadBlockedUsers();
  }

  Future<List<Map<String, dynamic>>> _loadBlockedUsers() async {
    if (_currentUserId.isEmpty) return [];
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('getMyBlockedUsers')
        .call();
    final data = result.data;
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  void _unblockUser(String userId, String name) {
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (ctx) {
        final dialogNavigator = Navigator.of(ctx);
        return AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('رفع الحظر', style: TextStyle(color: Colors.white)),
          content: Text('هل أنت متأكد من رفع الحظر عن $name؟',
              style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: dialogNavigator.pop,
              child: const Text('إلغاء', style: TextStyle(color: Colors.white24)),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  await _firestoreService.unblockUser(_currentUserId, userId);
                  if (!mounted) return;
                  setState(() => _blockedUsersFuture = _loadBlockedUsers());
                  dialogNavigator.pop();
                  messenger.showSnackBar(
                    const SnackBar(content: Text('تم رفع الحظر بنجاح ✅')),
                  );
                } catch (error) {
                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(content: Text('تعذر رفع الحظر: $error')),
                    );
                  }
                }
              },
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppTheme.royalGold),
              child: const Text('تأكيد',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text('قائمة الحظر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: AppTheme.background(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _blockedUsersFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator(color: AppTheme.royalGold));
              }
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('تعذر تحميل قائمة الحظر',
                          style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => setState(
                            () => _blockedUsersFuture = _loadBlockedUsers()),
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                );
              }

              final blockedUsers = snapshot.data ?? [];

              if (blockedUsers.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.block_rounded, size: 80, color: Colors.white.withValues(alpha: 0.1)),
                      const SizedBox(height: 16),
                      const Text('لا يوجد مستخدمون محظورون', style: TextStyle(color: Colors.white38)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                itemCount: blockedUsers.length,
                itemBuilder: (context, index) {
                  final user = blockedUsers[index];
                  final userId = user['uid'] as String? ?? '';
                  final name = user['name'] as String? ?? 'مستخدم';
                  final photo = user['profilePic'] as String? ?? '';

                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: AppTheme.glassContainer(
                      padding: const EdgeInsets.all(0),
                      opacity: 0.03,
                      child: Material(
                        color: Colors.transparent,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundImage: photo.isNotEmpty
                                ? NetworkImage(photo)
                                : null,
                            child: photo.isEmpty ? const Icon(Icons.person) : null,
                          ),
                          title: Text(name,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14)),
                          subtitle: Text('ID: ${user['royalId'] ?? userId}',
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 12)),
                          trailing: TextButton(
                            onPressed: userId.isEmpty
                                ? null
                                : () => _unblockUser(userId, name),
                            child: const Text('رفع الحظر',
                                style: TextStyle(
                                    color: Colors.redAccent,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
