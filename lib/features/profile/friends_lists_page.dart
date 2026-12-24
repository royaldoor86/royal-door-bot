import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../services/firestore_service.dart';
import '../../services/friends_service.dart';
import '../../services/game_invite_service.dart';
import '../../models/user_model.dart';
import 'user_details_view_page.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class FriendsListsPage extends StatelessWidget {
  final int initialIndex;
  const FriendsListsPage({super.key, this.initialIndex = 0});

  @override
  Widget build(BuildContext context) {
    final firestoreService = FirestoreService();
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return const Scaffold(backgroundColor: Color(0xFF020617), body: Center(child: Text('يرجى تسجيل الدخول', style: TextStyle(color: Colors.white))));

    return StableStreamBuilder<UserModel>(
      stream: firestoreService.streamUserData(user.uid),
      builder: (context, snapshot) {
        final userData = snapshot.data;
        
        return DefaultTabController(
          length: 3,
          initialIndex: initialIndex,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: const Color(0xFF020617),
              appBar: AppBar(
                title: const Text('قوائم التواصل الملكي', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                centerTitle: true,
                backgroundColor: const Color(0xFF1E293B),
                bottom: const TabBar(
                  labelColor: Colors.amber,
                  unselectedLabelColor: Colors.white38,
                  indicatorColor: Colors.amber,
                  tabs: [
                    Tab(text: 'أصدقاء'),
                    Tab(text: 'متابعة'),
                    Tab(text: 'معجبون'),
                  ],
                ),
              ),
              body: TabBarView(
                children: [
                  _FriendsList(userId: user.uid),
                  _UserListStream(
                    stream: firestoreService.streamUsersFromList(userData?.following ?? []),
                    emptyMessage: 'لم تقم بمتابعة أحد بعد',
                  ),
                  _UserListStream(
                    stream: firestoreService.streamUsersFromList(userData?.followers ?? []),
                    emptyMessage: 'لا يوجد معجبون حالياً',
                  ),
                ],
              ),
            ),
          ),
        );
      }
    );
  }
}

class _UserListStream extends StatelessWidget {
  final Stream<List<UserModel>> stream;
  final String emptyMessage;

  const _UserListStream({
    required this.stream,
    required this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    return StableStreamBuilder<List<UserModel>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Colors.amber));
        }

        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'تعذر تحميل القائمة: ${snapshot.error}',
                style: const TextStyle(color: Colors.white54, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final users = snapshot.data ?? [];

        if (users.isEmpty) {
          return Center(child: Text(emptyMessage, style: const TextStyle(color: Colors.white24)));
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: users.length,
          separatorBuilder: (context, index) => const Divider(color: Colors.white10, height: 20),
          itemBuilder: (context, index) {
            final user = users[index];
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              leading: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.3), width: 1.5),
                ),
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white10,
                  backgroundImage: user.profilePic.isNotEmpty ? NetworkImage(user.profilePic) : null,
                  child: user.profilePic.isEmpty ? const Icon(Icons.person, color: Colors.white38) : null,
                ),
              ),
              title: Text(user.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.white24),
              onTap: () {
                // فتح بروفايل المستخدم الحقيقي
                Navigator.push(context, MaterialPageRoute(builder: (_) => UserDetailsViewPage(user: user)));
              },
            );
          },
        );
      },
    );
  }
}

/// قائمة الأصدقاء باستخدام FriendsService
/// Friends list using FriendsService
class _FriendsList extends StatelessWidget {
  final String userId;
  const _FriendsList({required this.userId});

  @override
  Widget build(BuildContext context) {
    final friendsService = FriendsService();

    return StableStreamBuilder<List<Map<String, dynamic>>>(
      stream: friendsService.getFriendsStream(),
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
                  'حدث خطأ في تحميل الأصدقاء',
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

        final friends = snapshot.data ?? [];

        if (friends.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.people_outline, color: Colors.white24, size: 64),
                SizedBox(height: 16),
                Text(
                  'لا يوجد أصدقاء حالياً',
                  style: TextStyle(color: Colors.white24, fontSize: 16),
                ),
                SizedBox(height: 8),
                Text(
                  'ابدأ بإضافة أصدقاء للعب معهم',
                  style: TextStyle(color: Colors.white38, fontSize: 14),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: friends.length,
          separatorBuilder: (context, index) => const Divider(color: Colors.white10, height: 20),
          itemBuilder: (context, index) {
            final friend = friends[index];
            return _FriendTile(friend: friend);
          },
        );
      },
    );
  }
}

/// بطاقة عرض صديق واحد
/// Single friend tile widget
class _FriendTile extends StatelessWidget {
  final Map<String, dynamic> friend;
  const _FriendTile({required this.friend});

  @override
  Widget build(BuildContext context) {
    final name = friend['name'] as String? ?? 'Unknown';
    final email = friend['email'] as String? ?? '';
    final photo = friend['photo'] as String? ?? '';
    final friendId = friend['id'] as String;

    final displayName = name.isNotEmpty ? name : email;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.amber.withValues(alpha: 0.3), width: 2),
          ),
          child: CircleAvatar(
            radius: 28,
            backgroundColor: Colors.white10,
            backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
            child: photo.isEmpty
                ? const Icon(Icons.person, color: Colors.white38, size: 32)
                : null,
          ),
        ),
        title: Text(
          displayName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: name.isEmpty && email.isNotEmpty
            ? Text(
                email,
                style: const TextStyle(color: Colors.white38, fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: _InviteButton(friendId: friendId, friendName: displayName),
        onTap: () {
          // يمكن إضافة التنقل لصفحة البروفايل هنا
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('عرض بروفايل $displayName'),
              backgroundColor: Colors.amber,
              duration: const Duration(seconds: 2),
            ),
          );
        },
      ),
    );
  }
}

/// زر دعوة للعب
/// Invite to play button
class _InviteButton extends StatefulWidget {
  final String friendId;
  final String friendName;
  const _InviteButton({required this.friendId, required this.friendName});

  @override
  State<_InviteButton> createState() => _InviteButtonState();
}

class _InviteButtonState extends State<_InviteButton> {
  bool _isSending = false;
  final GameInviteService _gameInviteService = GameInviteService();

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: _isSending ? null : () => _showInviteDialog(context),
      icon: _isSending
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
              ),
            )
          : const Icon(Icons.games, size: 18),
      label: Text(_isSending ? 'جاري الإرسال...' : 'دعوة'),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.amber,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }

  void _showInviteDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text(
          'دعوة للعب',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'هل تريد دعوة ${widget.friendName} للعب؟',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إلغاء',
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _sendInvite(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
            ),
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendInvite(BuildContext context) async {
    setState(() => _isSending = true);

    try {
      // إنشاء دعوة اللعب
      await _gameInviteService.createGameInvite(
        receiverId: widget.friendId,
        gameType: 'royal_xo', // يمكن تغيير نوع اللعبة حسب الحاجة
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم إرسال الدعوة إلى ${widget.friendName}'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('فشل إرسال الدعوة: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }
}
