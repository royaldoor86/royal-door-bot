import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';
import '../services/firestore_service.dart';
import '../services/content_visibility_service.dart';
import '../models/privacy_model.dart';
import 'diaries/reels_feed_page.dart';
import 'diaries/single_post_page.dart';
import 'diaries/story_viewer.dart';
import 'diaries/hashtag_feed_page.dart';
import 'chat/individual_chat_page.dart';
import 'chat/group_chat_page.dart';
import 'family_chat_page.dart';
import 'profile/user_details_view_page.dart';
import '../models/user_model.dart';
import '../models/chat_model.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0A12),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E293B),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text(
            'الإشعارات',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.done_all, color: Colors.white70),
              onPressed: _markAllAsRead,
              tooltip: 'تعليم الكل كمقروء',
            ),
          ],
        ),
        body: StableStreamBuilder<QuerySnapshot>(
          stream: _db
              .collection('notifications')
              .doc(_currentUserId)
              .collection('items')
              .orderBy('timestamp', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppTheme.royalGold),
              );
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_none,
                      size: 80,
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'لا توجد إشعارات حالياً',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              );
            }

            final notifications = snapshot.data!.docs;
            final unreadCount = notifications
                .where((doc) => !((doc.data() as Map)['read'] ?? false))
                .length;

            return Column(
              children: [
                if (unreadCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    color: AppTheme.royalGold.withValues(alpha: 0.1),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.mark_email_unread,
                          color: AppTheme.royalGold,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'لديك $unreadCount إشعار غير مقروء',
                          style: const TextStyle(
                            color: AppTheme.royalGold,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: _markAllAsRead,
                          child: const Text(
                            'تعليم الكل كمقروء',
                            style: TextStyle(
                              color: AppTheme.royalGold,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(10),
                    itemCount: notifications.length,
                    itemBuilder: (context, index) {
                      final notification =
                          notifications[index].data() as Map<String, dynamic>;
                      final docId = notifications[index].id;
                      final isRead = notification['read'] ?? false;

                      return _buildNotificationCard(
                        notification,
                        docId,
                        isRead,
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildNotificationCard(
    Map<String, dynamic> notification,
    String docId,
    bool isRead,
  ) {
    final String title = notification['title'] ?? 'إشعار جديد';
    // بعض الإشعارات القديمة تكتب النص في 'message' بدل 'body'
    final String body =
        notification['body'] ?? notification['message'] ?? '';
    final String type = notification['type'] ?? 'general';
    final String? senderId = notification['senderId'];
    final String? senderName = notification['senderName'];
    final String? senderPic = notification['senderPic'];
    String? targetId = notification['targetId'];
    String? targetType = notification['targetType'];
    String? storyId = notification['storyId'];
    String? postId = notification['postId'];
    String? reelId = notification['reelId'];
    String? commentId = notification['commentId'];
    String? roomId = notification['roomId'];
    String? familyId = notification['familyId'];
    String? hashtagTag;
    final tagsRaw = notification['tags'];
    if (tagsRaw is List && tagsRaw.isNotEmpty) {
      hashtagTag = tagsRaw.first?.toString();
    } else if (tagsRaw is String && tagsRaw.isNotEmpty) {
      hashtagTag = tagsRaw.split(',').first;
    }
    // بعض الإشعارات القديمة تخزّن المعرفات داخل خريطة data
    final dynamic data = notification['data'];
    if (data is Map) {
      targetId ??= data['postId'] ?? data['reelId'] ?? data['targetId'];
      targetType ??= data['contentType'] ?? data['targetType'];
      if (targetType == null && data['reelId'] != null) targetType = 'reel';
      if (targetType == null && data['postId'] != null) targetType = 'post';
      storyId ??= data['storyId'];
      postId ??= data['postId'];
      reelId ??= data['reelId'];
      commentId ??= data['commentId'];
      roomId ??= data['roomId'];
      familyId ??= data['familyId'];
    }
    final Timestamp? timestamp = notification['timestamp'];

    return GestureDetector(
      onTap: () => _handleNotificationTap(docId, type, targetId, targetType,
          senderId,
          storyId: storyId,
          postId: postId,
          reelId: reelId,
          commentId: commentId,
          roomId: roomId,
          familyId: familyId,
          hashtagTag: hashtagTag),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: isRead
              ? Colors.white.withValues(alpha: 0.02)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: isRead
                ? Colors.white.withValues(alpha: 0.05)
                : AppTheme.royalGold.withValues(alpha: 0.3),
            width: isRead ? 1 : 2,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: _getNotificationColor(type).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: senderPic != null && senderPic.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SmartCachedImage(
                        imageUrl: senderPic,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => const Center(
                          child: CircularProgressIndicator(
                            color: AppTheme.royalGold,
                            strokeWidth: 2,
                          ),
                        ),
                        errorWidget: (context, url, error) => Icon(
                          _getNotificationIcon(type),
                          color: _getNotificationColor(type),
                          size: 24,
                        ),
                      ),
                    )
                  : Icon(
                      _getNotificationIcon(type),
                      color: _getNotificationColor(type),
                      size: 24,
                    ),
            ),
            const SizedBox(width: 15),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight:
                                isRead ? FontWeight.normal : FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppTheme.royalGold,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 13,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (senderName != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.person,
                          size: 12,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          senderName,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    _formatTimestamp(timestamp),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.3),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'like':
        return Icons.favorite;
      case 'comment':
        return Icons.comment;
      case 'follow':
        return Icons.person_add;
      case 'friend_request':
        return Icons.person_add_alt_1;
      case 'gift':
        return Icons.card_giftcard;
      case 'badge':
        return Icons.workspace_premium;
      case 'system':
        return Icons.notifications;
      case 'mention':
        return Icons.alternate_email;
      case 'hashtag':
        return Icons.tag;
      default:
        return Icons.notifications;
    }
  }

  Color _getNotificationColor(String type) {
    switch (type) {
      case 'like':
        return Colors.red;
      case 'comment':
        return Colors.blue;
      case 'follow':
        return Colors.green;
      case 'friend_request':
        return Colors.purple;
      case 'gift':
        return Colors.pink;
      case 'badge':
        return Colors.amber;
      case 'system':
        return Colors.cyan;
      case 'mention':
        return Colors.pinkAccent;
      case 'hashtag':
        return Colors.deepOrange;
      default:
        return Colors.grey;
    }
  }

  String _formatTimestamp(Timestamp? timestamp) {
    if (timestamp == null) return '';

    final now = DateTime.now();
    final notificationTime = timestamp.toDate();
    final difference = now.difference(notificationTime);

    if (difference.inMinutes < 1) {
      return 'الآن';
    } else if (difference.inMinutes < 60) {
      return 'منذ ${difference.inMinutes} دقيقة';
    } else if (difference.inHours < 24) {
      return 'منذ ${difference.inHours} ساعة';
    } else if (difference.inDays < 7) {
      return 'منذ ${difference.inDays} يوم';
    } else {
      return '${notificationTime.day}/${notificationTime.month}/${notificationTime.year}';
    }
  }

  Future<void> _handleNotificationTap(
    String docId,
    String type,
    String? targetId,
    String? targetType,
    String? senderId, {
    String? storyId,
    String? postId,
    String? reelId,
    String? commentId,
    String? roomId,
    String? familyId,
    String? hashtagTag,
  }) async {
    // تعليم الإشعار كمقروء أولاً
    await _markAsRead(docId);

    // التنقل بناءً على نوع الإشعار
    if (!mounted) return;

    switch (type) {
      case 'follow':
      case 'friend_request':
        if (senderId != null) {
          _navigateToUserProfile(senderId);
        }
        break;
      case 'like':
      case 'comment':
        if (targetId != null && targetType != null) {
          _navigateToPost(targetId, targetType, commentId: commentId);
        }
        break;
      case 'post':
        // إشعار "نشر منشوراً جديداً" — يفتح المنشور مباشرة
        if (postId != null) {
          _navigateToPost(postId, 'post', commentId: commentId);
        }
        break;
      case 'story':
      case 'story_reply':
        // إشعار قصة جديدة أو رد على قصة — يفتح القصة مباشرة
        final sid = storyId;
        if (sid != null) {
          _openStory(sid);
        }
        break;
      case 'reel':
        // إشعار "نشر ريلزاً جديداً" — يفتح الريلز مباشرة
        final rid = reelId;
        if (rid != null) {
          _openReel(rid);
        }
        break;
      case 'mention':
      case 'hashtag':
        // إشعار الإشارة @ أو الهاشتاق # — يفتح المحتوى المُشار فيه
        await _openSocialContent(
          targetType: targetType,
          targetId: targetId,
          postId: postId,
          reelId: reelId,
          storyId: storyId,
          roomId: roomId,
          familyId: familyId,
          commentId: commentId,
          senderId: senderId,
          hashtagTag: hashtagTag,
        );
        break;
      case 'gift':
      case 'badge':
      case 'reward':
        // التنقل إلى صفحة البروفايل للمستخدم
        if (senderId != null) {
          _navigateToUserProfile(senderId);
        }
        break;
      case 'chat':
      case 'message':
        if (targetId != null) {
          _navigateToChat(targetId);
        }
        break;
      case 'room_invite':
      case 'voice_room':
        if (targetId != null) {
          _navigateToRoom(targetId);
        }
        break;
      case 'royal_id_request':
        // الإشعارات الخاصة بطلب تغيير الآيدي الملكي
        break;
      case 'system':
      case 'announcement':
        // الإشعارات النظامية لا تتطلب تنقل
        break;
      case 'level_up':
        // التنقل إلى صفحة المستوى عند ترقية المستوى
        if (senderId != null) {
          _navigateToUserProfile(senderId);
        }
        break;
      default:
        // التنقل الافتراضي إلى البروفايل إذا كان هناك senderId
        if (senderId != null) {
          _navigateToUserProfile(senderId);
        }
    }
  }

  Future<void> _navigateToUserProfile(String userId) async {
    try {
      final userDoc = await _db.collection('users').doc(userId).get();
      if (!userDoc.exists) return;

      final userData =
          UserModel.fromMap(userDoc.data() as Map<String, dynamic>, userId);
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => UserDetailsViewPage(user: userData),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error navigating to user profile: $e');
    }
  }

  Future<void> _navigateToPost(String postId, String postType,
      {String? commentId}) async {
    if (!mounted) return;
    try {
      if (postType == 'reel') {
        await _openReel(postId, focusCommentId: commentId);
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SinglePostPage(
              postId: postId,
              focusCommentId: commentId,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error navigating to post: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح المحتوى'),
            backgroundColor: AppTheme.royalGold,
          ),
        );
      }
    }
  }

  /// فتح الريلز مباشرة — يجلب ناشر الريلز ثم يفتح الفيد عنده
  Future<void> _openReel(String reelId, {String? focusCommentId}) async {
    try {
      final doc = await _db.collection('reels').doc(reelId).get();
      if (!mounted) return;
      final authorId = doc.data()?['authorId'] as String?;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReelsFeedPage(
            reelId: reelId,
            authorId: authorId,
            focusCommentId: focusCommentId,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Error opening reel: $e');
    }
  }

  /// فتح القصة مباشرة — يجلب القصص الحديثة ويحدد موضع القصة المُشعِر بها
  Future<void> _openStory(String storyId) async {
    try {
      final stories = await ContentVisibilityService.instance
          .filterStream(
            FirestoreService().streamStories(),
            authorIdOf: (s) => s.userId,
            isPublicContentOf: (s) => s.privacy == PrivacyLevel.public,
          )
          .first;
      if (!mounted) return;
      final index = stories.indexWhere((s) => s.id == storyId);
      if (index < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('هذه القصة لم تعد متاحة'),
            backgroundColor: AppTheme.royalGold,
          ),
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StoryViewer(stories: stories, initialIndex: index),
        ),
      );
    } catch (e) {
      debugPrint('Error opening story: $e');
    }
  }

  /// فتح المحتوى الذي يحتوي على منشن أو هاشتاق بناءً على نوعه
  Future<void> _openSocialContent({
    String? targetType,
    String? targetId,
    String? postId,
    String? reelId,
    String? storyId,
    String? roomId,
    String? familyId,
    String? commentId,
    String? senderId,
    String? hashtagTag,
  }) async {
    switch (targetType) {
      case 'post':
        final id = postId ?? targetId;
        if (id != null) {
          await _navigateToPost(id, 'post', commentId: commentId);
        }
        break;
      case 'reel':
        final id = reelId ?? targetId;
        if (id != null) {
          await _openReel(id, focusCommentId: commentId);
        }
        break;
      case 'story':
        final id = storyId ?? targetId;
        if (id != null) {
          await _openStory(id);
        }
        break;
      case 'chat':
        final id = roomId ?? targetId;
        if (id != null) {
          await _navigateToChat(id);
        }
        break;
      case 'family_chat':
        final id = familyId ?? targetId;
        if (id != null) {
          await _navigateToFamilyChat(id);
        }
        break;
      default:
        // إشعارات هاشتاق بدون محتوى محدد — نفتح صفحة الهاشتاق أو بروفايل المُرسِل
        if (hashtagTag != null && hashtagTag.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => HashtagFeedPage(tag: hashtagTag),
            ),
          );
        } else if (senderId != null) {
          _navigateToUserProfile(senderId);
        }
    }
  }

  Future<void> _navigateToChat(String roomId) async {
    try {
      final roomDoc =
          await _db.collection('chatRooms').doc(roomId).get();
      if (!mounted || !roomDoc.exists) return;
      final room = ChatRoomModel.fromMap(
          roomDoc.data() as Map<String, dynamic>, roomDoc.id);
      if (room.isGroup || room.participants.length > 2) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => GroupChatPage(room: room)),
        );
        return;
      }
      final otherUserId = room.participants.firstWhere(
        (id) => id != _currentUserId,
        orElse: () => '',
      );
      if (otherUserId.isEmpty) return;
      final userDoc =
          await _db.collection('users').doc(otherUserId).get();
      if (!mounted || !userDoc.exists) return;
      final otherUser = UserModel.fromMap(
          userDoc.data() as Map<String, dynamic>, otherUserId);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              IndividualChatPage(otherUser: otherUser, roomId: roomId),
        ),
      );
    } catch (e) {
      debugPrint('Error navigating to chat: $e');
    }
  }

  Future<void> _navigateToFamilyChat(String familyId) async {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FamilyChatPage(familyId: familyId)),
    );
  }

  Future<void> _navigateToRoom(String roomId) async {
    // يمكن إضافة التنقل إلى الغرف الصوتية هنا
    // حالياً سنعرض رسالة أن هذه الميزة قيد التطوير
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('سيتم إضافة التنقل إلى الغرف الصوتية قريباً'),
          backgroundColor: AppTheme.royalGold,
        ),
      );
    }
  }

  Future<void> _markAsRead(String docId) async {
    try {
      await _db
          .collection('notifications')
          .doc(_currentUserId)
          .collection('items')
          .doc(docId)
          .update({'read': true});
      HapticFeedback.lightImpact();
    } catch (e) {
      debugPrint('Error marking notification as read: $e');
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      final snapshot = await _db
          .collection('notifications')
          .doc(_currentUserId)
          .collection('items')
          .where('read', isEqualTo: false)
          .get();

      final batch = _db.batch();
      for (var doc in snapshot.docs) {
        batch.update(doc.reference, {'read': true});
      }
      await batch.commit();

      if (mounted) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تعليم جميع الإشعارات كمقروء'),
            backgroundColor: AppTheme.royalGold,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error marking all notifications as read: $e');
    }
  }
}
