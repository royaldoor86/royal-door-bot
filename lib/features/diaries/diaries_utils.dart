import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:gal/gal.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../../models/post_model.dart';
import '../../models/chat_model.dart';
import '../../models/user_model.dart';
import '../../models/reel_model.dart';
import 'widgets/mention_text.dart';
import '../../services/firestore_service.dart';
import '../../app_theme.dart';
import '../../widgets/social_autocomplete_field.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
String formatPostDate(DateTime dt) {
  try {
    final now = DateTime.now();
    final localDt = dt.toLocal();
    final diff = now.difference(localDt);

    if (diff.inSeconds < 60) return 'الآن';
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      if (m == 1) return 'منذ دقيقة';
      return 'منذ $m دقيقة';
    }
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return DateFormat('d MMMM yyyy', 'ar').format(localDt);
  } catch (e) {
    return DateFormat('yyyy-MM-dd').format(dt);
  }
}

Future<bool> _ensureGalleryAccess(BuildContext context) async {
  try {
    if (await Gal.hasAccess()) return true;
    if (await Gal.requestAccess()) return true;
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('يلزم إذن الوصول إلى المعرض لحفظ الملف')),
    );
  }
  return false;
}

Future<void> _saveRemoteToGallery(String url, {required bool isVideo}) async {
  final tempDir = await getTemporaryDirectory();
  final path =
      '${tempDir.path}/royal_dl_${DateTime.now().millisecondsSinceEpoch}_${url.hashCode.abs()}.${isVideo ? 'mp4' : 'jpg'}';
  await Dio().download(url, path);
  if (isVideo) {
    await Gal.putVideo(path);
  } else {
    await Gal.putImage(path);
  }
  try {
    await File(path).delete();
  } catch (_) {}
}

Future<void> downloadMedia(BuildContext context, String url,
    {required bool isImage}) async {
  if (url.isEmpty) return;
  // على الويب لا يوجد معرض صور — نفتح الملف في تبويب جديد
  if (kIsWeb) {
    try {
      await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank');
    } catch (_) {}
    return;
  }
  try {
    if (!await _ensureGalleryAccess(context)) return;
    await _saveRemoteToGallery(url, isVideo: !isImage);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم الحفظ في المعرض ✅')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('فشل التحميل')));
    }
  }
}

Future<void> downloadPostMedia(BuildContext context, PostModel post) async {
  final List<({String url, bool isVideo})> media = [];
  if (post.videoUrl != null && post.videoUrl!.isNotEmpty) {
    media.add((url: post.videoUrl!, isVideo: true));
  } else {
    final urls = (post.imageUrls != null && post.imageUrls!.isNotEmpty)
        ? post.imageUrls!
        : (post.imageUrl != null && post.imageUrl!.isNotEmpty
            ? [post.imageUrl!]
            : <String>[]);
    for (final u in urls) {
      if (u.isNotEmpty) media.add((url: u, isVideo: false));
    }
  }

  if (media.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد وسائط في هذا المنشور')));
    }
    return;
  }

  // على الويب لا يوجد معرض — نفتح أول وسائط في تبويب جديد
  if (kIsWeb) {
    try {
      await launchUrl(Uri.parse(media.first.url),
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank');
    } catch (_) {}
    return;
  }

  try {
    if (!await _ensureGalleryAccess(context)) return;
    var saved = 0;
    for (final m in media) {
      try {
        await _saveRemoteToGallery(m.url, isVideo: m.isVideo);
        saved++;
      } catch (_) {}
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(saved > 0
                ? 'تم حفظ $saved ملف في المعرض ✅'
                : 'فشل تحميل الوسائط')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('فشل التحميل')));
    }
  }
}

Future<void> sharePostWithMedia(BuildContext context, PostModel post) async {
  const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.royaldoor.live';
  const String appStoreUrl = 'https://apps.apple.com/app/id6739543323';
  final String shareLink = 'https://royaldur.app/post/${post.id}';

  final String shareText = '''
👑 رويال دور - Royal Dur 👑
🌟 منشور ملكي من: ${post.authorName}
📝 "${post.content.take(150)}"
🔗 $shareLink
📥 Android: $playStoreUrl
🍎 iOS: $appStoreUrl
''';

  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1A1A1A),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 15),
          const Text('مشاركة المنشور',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          const SizedBox(height: 20),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.blueAccent,
                child: Icon(Icons.send_rounded, color: Colors.white)),
            title: const Text('إرسال للأصدقاء (داخل التطبيق)',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _showShareToFriendsSheet(context, post, shareLink);
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.purple,
                child: Icon(Icons.photo_library, color: Colors.white)),
            title: const Text('مشاركة إلى قصتي',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _sharePostToStory(context, post);
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.orange,
                child: Icon(Icons.group, color: Colors.white)),
            title: const Text('مشاركة إلى مجموعتي',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _sharePostToFamily(context, post);
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.teal,
                child: Icon(Icons.groups, color: Colors.white)),
            title: const Text('مشاركة إلى مجموعة',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _showShareToGroupSheet(
                  context,
                  'POST_CARD|${post.id}|${post.authorName}|${post.content.take(50)}|${(post.imageUrls?.isNotEmpty == true) ? post.imageUrls![0] : (post.imageUrl ?? "")}');
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.green,
                child: Icon(Icons.link, color: Colors.white)),
            title: const Text('نسخ رابط المنشور',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              Clipboard.setData(ClipboardData(text: shareLink));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('تم نسخ الرابط بنجاح ✅'),
                    backgroundColor: Colors.green),
              );
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: AppTheme.royalGold,
                child: Icon(Icons.share, color: Colors.black)),
            title: const Text('مشاركة للتطبيقات الخارجية',
                style: TextStyle(color: Colors.white)),
            onTap: () async {
              Navigator.pop(ctx);
              try {
                final String? imgUrl = (post.imageUrls?.isNotEmpty == true)
                    ? post.imageUrls![0]
                    : post.imageUrl;
                if (imgUrl != null && imgUrl.isNotEmpty) {
                  final res = await http.get(Uri.parse(imgUrl));
                  final dir = await getTemporaryDirectory();
                  final file = File('${dir.path}/share_img.jpg');
                  await file.writeAsBytes(res.bodyBytes);
                  await Share.shareXFiles([XFile(file.path)], text: shareText);
                } else {
                  await Share.share(shareText);
                }
              } catch (e) {
                await Share.share(shareText);
              }
            },
          ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
}

void _showShareToFriendsSheet(
    BuildContext context, PostModel post, String link) {
  final FirestoreService fs = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final Set<String> sentTo = {};

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF121212),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const Padding(
                padding: EdgeInsets.all(20),
                child: Text('مشاركة مع الأصدقاء',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold))),
            Expanded(
              child: StableStreamBuilder<List<UserModel>>(
                stream: fs.streamFriends(uid),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.royalGold));
                  }
                  final friends = snap.data!;
                  return ListView.builder(
                    controller: scrollController,
                    itemCount: friends.length,
                    itemBuilder: (context, i) {
                      final f = friends[i];
                      final bool isSent = sentTo.contains(f.uid);
                      return ListTile(
                        leading: CircleAvatar(
                            backgroundImage:
                                CachedNetworkImageProvider(f.profilePic)),
                        title: Text(f.name,
                            style: const TextStyle(color: Colors.white)),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  isSent ? Colors.grey : AppTheme.royalGold),
                          onPressed: isSent
                              ? null
                              : () async {
                                  try {
                                    final roomId =
                                        await fs.ensureChatRoomExists(uid, f.uid);
                                    await fs.sendMessage(
                                        roomId,
                                        MessageModel(
                                            id: '',
                                            senderId: uid,
                                            text:
                                                'POST_CARD|${post.id}|${post.authorName}|${post.content.take(50)}|${(post.imageUrls?.isNotEmpty == true) ? post.imageUrls![0] : (post.imageUrl ?? "")}',
                                            timestamp: DateTime.now(),
                                            type: MessageType.text));
                                    setModalState(() {
                                      sentTo.add(f.uid);
                                    });
                                  } catch (e) {
                                    debugPrint('Share post to friend failed: $e');
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                        content: Text('فشل الإرسال: $e'),
                                        backgroundColor: Colors.red,
                                      ));
                                    }
                                  }
                                },
                          child: Text(isSent ? 'تم' : 'إرسال'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void openCommentsSheet(BuildContext context, PostModel post,
    {String? focusCommentId}) {
  final FirestoreService firestoreService = FirestoreService();
  final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final TextEditingController controller = TextEditingController();

  // لتعقب الرد على تعليق معين
  String? replyingToId;
  String? replyingToName;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final double keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
        final double safeAreaBottom = MediaQuery.of(context).padding.bottom;

        return Container(
          height: MediaQuery.of(context).size.height * 0.85,
          decoration: BoxDecoration(
            color: const Color(0xFF121212).withValues(alpha: 0.98),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 15),
              Container(
                  width: 45,
                  height: 5,
                  decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(10))),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('التعليقات',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
              ),

              Expanded(
                child: StableStreamBuilder<List<Map<String, dynamic>>>(
                  stream: firestoreService.streamPostComments(post.id),
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(
                          child: CircularProgressIndicator(
                              color: AppTheme.royalGold));
                    }
                    final allComments = snap.data!;

                    // فصل التعليقات الأساسية عن الردود
                    final mainComments = allComments
                        .where((c) => c['parentId'] == null)
                        .toList();

                    return ListView.builder(
                      padding: const EdgeInsets.only(
                          left: 16, right: 16, bottom: 20),
                      itemCount: mainComments.length,
                      itemBuilder: (context, i) {
                        final cm = mainComments[i];
                        final String commentId = cm['id'];
                        final List replies = allComments
                            .where((c) => c['parentId'] == commentId)
                            .toList();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildCommentItem(context, cm, post.id, currentUid,
                                firestoreService, (id, name) {
                              setModalState(() {
                                replyingToId = id;
                                replyingToName = name;
                              });
                            }, highlight: cm['id'] == focusCommentId),

                            // عرض الردود تحت التعليق
                            if (replies.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(right: 40),
                                child: Column(
                                  children: replies
                                      .map((reply) => _buildCommentItem(
                                              context,
                                              reply,
                                              post.id,
                                              currentUid,
                                              firestoreService, (id, name) {
                                            setModalState(() {
                                              replyingToId =
                                                  commentId; // الردود ترتبط بالتعليق الأب
                                              replyingToName = name;
                                            });
                                          },
                                          isReply: true,
                                          highlight:
                                              reply['id'] == focusCommentId))
                                      .toList(),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),

              // شريط كتابة التعليق
              Container(
                padding: EdgeInsets.only(
                    bottom: keyboardHeight > 0
                        ? keyboardHeight + 15
                        : safeAreaBottom + 25,
                    left: 16,
                    right: 16,
                    top: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  border: Border(
                      top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.05))),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (replyingToName != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8, right: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.reply,
                                color: AppTheme.royalGold, size: 16),
                            const SizedBox(width: 5),
                            Text('الرد على $replyingToName',
                                style: const TextStyle(
                                    color: AppTheme.royalGold, fontSize: 12)),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => setModalState(() {
                                replyingToId = null;
                                replyingToName = null;
                              }),
                              child: const Icon(Icons.close,
                                  color: Colors.white38, size: 16),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(25),
                            ),
                            child: SocialAutocompleteField(
                              controller: controller,
                              maxLines: null,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15),
                              decoration: const InputDecoration(
                                hintText: 'اكتب تعليقاً ملكياً...',
                                hintStyle: TextStyle(color: Colors.white24),
                                border: InputBorder.none,
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        GestureDetector(
                          onTap: () async {
                            final text = controller.text.trim();
                            if (text.isEmpty) return;
                            final user = await firestoreService
                                .streamUserData(currentUid)
                                .first;
                            await firestoreService.addPostComment(
                              post.id,
                              currentUid,
                              user.name,
                              user.profilePic,
                              text,
                              parentId: replyingToId,
                              replyToName: replyingToName,
                            );
                            controller.clear();
                            setModalState(() {
                              replyingToId = null;
                              replyingToName = null;
                            });
                            FocusScope.of(context).unfocus();
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: const BoxDecoration(
                                color: AppTheme.royalGold,
                                shape: BoxShape.circle),
                            child: const Icon(Icons.send_rounded,
                                color: Colors.black, size: 22),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Widget _buildCommentItem(
    BuildContext context,
    Map<String, dynamic> cm,
    String postId,
    String currentUid,
    FirestoreService fs,
    Function(String, String) onReply,
    {bool isReply = false, bool highlight = false}) {
  final bool isMe = cm['userId'] == currentUid;
  final List likes = List.from(cm['likes'] ?? []);
  final bool isLiked = likes.contains(currentUid);

  return Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
            radius: isReply ? 15 : 20,
            backgroundImage: CachedNetworkImageProvider(cm['userPic'] ?? '')),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: isReply ? 0.03 : 0.06),
                  borderRadius: BorderRadius.circular(15),
                  border: highlight
                      ? Border.all(color: AppTheme.royalGold, width: 1.5)
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(cm['userName'] ?? '',
                            style: TextStyle(
                                color: AppTheme.royalGold,
                                fontWeight: FontWeight.bold,
                                fontSize: isReply ? 11 : 13)),
                        if (isMe)
                          GestureDetector(
                            onTapDown: (details) => _showCommentMenu(
                                context, postId, cm, details.globalPosition),
                            child: const Icon(Icons.more_horiz,
                                color: Colors.white38, size: 18),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (cm['replyToName'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('@${cm['replyToName']}',
                            style: const TextStyle(
                                color: Colors.blueAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      ),
                    MentionTagText(cm['text'] ?? '',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () =>
                        fs.togglePostCommentLike(postId, cm['id'], currentUid),
                    child: Row(
                      children: [
                        Icon(isLiked ? Icons.favorite : Icons.favorite_border,
                            color: isLiked ? Colors.redAccent : Colors.white38,
                            size: 14),
                        if (likes.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Text('${likes.length}',
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 11)),
                        ]
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  GestureDetector(
                    onTap: () => onReply(cm['id'], cm['userName']),
                    child: const Text('رد',
                        style: TextStyle(
                            color: Colors.white38,
                            fontSize: 11,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 20),
                  Text(
                      formatPostDate(
                          (cm['createdAt'] as Timestamp?)?.toDate() ??
                              DateTime.now()),
                      style:
                          const TextStyle(color: Colors.white24, fontSize: 10)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

void _showCommentMenu(BuildContext context, String postId,
    Map<String, dynamic> comment, Offset position) {
  final FirestoreService fs = FirestoreService();
  showMenu(
    context: context,
    position: RelativeRect.fromLTRB(position.dx, position.dy, 20, 0),
    color: const Color(0xFF1E1E1E),
    items: [
      const PopupMenuItem(
          value: 'edit',
          child: Text('تعديل', style: TextStyle(color: Colors.white))),
      const PopupMenuItem(
          value: 'delete',
          child: Text('حذف', style: TextStyle(color: Colors.redAccent))),
    ],
  ).then((val) {
    if (val == 'edit') _showEditCommentDialog(context, postId, comment);
    if (val == 'delete') fs.deletePostComment(postId, comment['id']);
  });
}

void _showEditCommentDialog(
    BuildContext context, String postId, Map<String, dynamic> comment) {
  final TextEditingController editController =
      TextEditingController(text: comment['text']);
  final FirestoreService fs = FirestoreService();

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('تعديل التعليق',
          style: TextStyle(color: Colors.white, fontSize: 16)),
      content: TextField(
        controller: editController,
        maxLines: null,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: AppTheme.royalGold)),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('إلغاء', style: TextStyle(color: Colors.white38))),
        TextButton(
            onPressed: () async {
              if (editController.text.trim().isNotEmpty) {
                await fs.editPostComment(
                    postId, comment['id'], editController.text.trim());
                if (context.mounted) Navigator.pop(ctx);
              }
            },
            child:
                const Text('حفظ', style: TextStyle(color: AppTheme.royalGold))),
      ],
    ),
  );
}

void _sharePostToStory(BuildContext context, PostModel post) async {
  final FirestoreService fs = FirestoreService();
  final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  if (uid.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('يجب تسجيل الدخول أولاً'), backgroundColor: Colors.red),
    );
    return;
  }

  try {
    // الحصول على بيانات المستخدم
    final userData = await fs.streamUserData(uid).first;

    // إنشاء قصة مشتركة من المنشور
    String? storyImageUrl;
    final String? postImageUrl = (post.imageUrls?.isNotEmpty == true)
        ? post.imageUrls![0]
        : post.imageUrl;
    final String storyText = post.content.take(100);
    final bool isTextOnly = postImageUrl == null || postImageUrl.isEmpty;

    if (postImageUrl != null && postImageUrl.isNotEmpty) {
      // استخدام صورة المنشور كقصة
      storyImageUrl = postImageUrl;
    } else {
      // إذا لم توجد صورة، سنعرض نص المنشور فقط
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('سيتم مشاركة نص المنشور فقط'),
            backgroundColor: AppTheme.royalGold),
      );
    }

    // إضافة القصة مع مرجع المنشور
    await fs.addStory(
      userId: uid,
      userName: userData.name,
      userPic: userData.profilePic,
      imageUrl: storyImageUrl,
      videoUrl: null,
      postReference: post.id,
      postContent: post.content.take(100),
      postAuthorName: post.authorName,
      storyText: storyText,
      storyBackgroundColor:
          isTextOnly ? const Color(0xFF121212).toARGB32().toString() : null,
    );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تمت مشاركة المنشور إلى قصتك ✅'),
            backgroundColor: Colors.green),
      );
    }
  } catch (e) {
    debugPrint('Error sharing post to story: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.red),
      );
    }
  }
}

void _sharePostToFamily(BuildContext context, PostModel post) async {
  final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  if (uid.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('يجب تسجيل الدخول أولاً'), backgroundColor: Colors.red),
    );
    return;
  }

  try {
    // الحصول على بيانات المستخدم للتحقق من العائلة
    final userDoc =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final familyId = userDoc.data()?['familyId'];

    if (familyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('أنت لست عضواً في أي عائلة'),
            backgroundColor: Colors.orange),
      );
      return;
    }

    // إضافة المنشور إلى محادثة العائلة
    final familyChatRef = FirebaseFirestore.instance
        .collection('families')
        .doc(familyId)
        .collection('messages');

    await familyChatRef.add({
      'senderId': uid,
      'senderName': userDoc.data()?['name'] ?? '',
      'senderPic': userDoc.data()?['profilePic'] ?? '',
      'text': 'منشور مشترك: ${post.content.take(100)}',
      'postId': post.id,
      'postAuthorName': post.authorName,
      'postContent': post.content,
      'postImage': (post.imageUrls?.isNotEmpty == true)
          ? post.imageUrls![0]
          : post.imageUrl,
      'timestamp': FieldValue.serverTimestamp(),
      'type': 'post_share',
      'reactions': <String, String>{},
    });

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تمت مشاركة المنشور إلى مجموعتك ✅'),
            backgroundColor: Colors.green),
      );
    }
  } catch (e) {
    debugPrint('Error sharing post to family: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.red),
      );
    }
  }
}

Future<void> shareReelWithMedia(BuildContext context, ReelModel reel) async {
  const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.royaldoor.live';
  const String appStoreUrl = 'https://apps.apple.com/app/id6739543323';
  final String shareLink = 'https://royaldur.app/reel/${reel.id}';

  final String shareText = '''
👑 رويال دور - Royal Dur 👑
🎬 ريلز ملكي من: ${reel.authorName}
📝 "${reel.caption.take(150)}"
🔗 $shareLink
📥 Android: $playStoreUrl
🍎 iOS: $appStoreUrl
''';

  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1A1A1A),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 15),
          const Text('مشاركة الريلز',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          const SizedBox(height: 20),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.blueAccent,
                child: Icon(Icons.send_rounded, color: Colors.white)),
            title: const Text('إرسال للأصدقاء (داخل التطبيق)',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _showReelShareToFriendsSheet(context, reel, shareLink);
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.teal,
                child: Icon(Icons.groups, color: Colors.white)),
            title: const Text('مشاركة إلى مجموعة',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              _showShareToGroupSheet(
                  context,
                  'REEL_CARD|${reel.id}|${reel.authorName}|${reel.caption.take(50)}|${reel.thumbnailUrl ?? ""}');
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: Colors.green,
                child: Icon(Icons.link, color: Colors.white)),
            title: const Text('نسخ رابط الريلز',
                style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(ctx);
              Clipboard.setData(ClipboardData(text: shareLink));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('تم نسخ الرابط بنجاح ✅'),
                    backgroundColor: Colors.green),
              );
            },
          ),
          ListTile(
            leading: const CircleAvatar(
                backgroundColor: AppTheme.royalGold,
                child: Icon(Icons.share, color: Colors.black)),
            title: const Text('مشاركة للتطبيقات الخارجية',
                style: TextStyle(color: Colors.white)),
            onTap: () async {
              Navigator.pop(ctx);
              try {
                if (reel.thumbnailUrl != null && reel.thumbnailUrl!.isNotEmpty) {
                  final res = await http.get(Uri.parse(reel.thumbnailUrl!));
                  final dir = await getTemporaryDirectory();
                  final file = File('${dir.path}/share_reel.jpg');
                  await file.writeAsBytes(res.bodyBytes);
                  await Share.shareXFiles([XFile(file.path)], text: shareText);
                } else {
                  await Share.share(shareText);
                }
              } catch (e) {
                await Share.share(shareText);
              }
            },
          ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
}

void _showReelShareToFriendsSheet(
    BuildContext context, ReelModel reel, String link) {
  final FirestoreService fs = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final Set<String> sentTo = {};

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF121212),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const Padding(
                padding: EdgeInsets.all(20),
                child: Text('مشاركة مع الأصدقاء',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold))),
            Expanded(
              child: StableStreamBuilder<List<UserModel>>(
                stream: fs.streamFriends(uid),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.royalGold));
                  }
                  final friends = snap.data!;
                  return ListView.builder(
                    controller: scrollController,
                    itemCount: friends.length,
                    itemBuilder: (context, i) {
                      final f = friends[i];
                      final bool isSent = sentTo.contains(f.uid);
                      return ListTile(
                        leading: CircleAvatar(
                            backgroundImage:
                                CachedNetworkImageProvider(f.profilePic)),
                        title: Text(f.name,
                            style: const TextStyle(color: Colors.white)),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  isSent ? Colors.grey : AppTheme.royalGold),
                          onPressed: isSent
                              ? null
                              : () async {
                                  try {
                                    final roomId =
                                        await fs.ensureChatRoomExists(uid, f.uid);
                                    await fs.sendMessage(
                                        roomId,
                                        MessageModel(
                                            id: '',
                                            senderId: uid,
                                            text:
                                                'REEL_CARD|${reel.id}|${reel.authorName}|${reel.caption.take(50)}|${reel.thumbnailUrl ?? ""}',
                                            timestamp: DateTime.now(),
                                            type: MessageType.text));
                                    setModalState(() {
                                      sentTo.add(f.uid);
                                    });
                                  } catch (e) {
                                    debugPrint('Share reel to friend failed: $e');
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                        content: Text('فشل الإرسال: $e'),
                                        backgroundColor: Colors.red,
                                      ));
                                    }
                                  }
                                },
                          child: Text(isSent ? 'تم' : 'إرسال'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// يعرض مجموعات المستخدم (غرف الدردشة الجماعية) لإرسال بطاقة منشور/ريلز إليها
void _showShareToGroupSheet(BuildContext context, String cardText) {
  final FirestoreService fs = FirestoreService();
  final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final Set<String> sentTo = {};

  if (uid.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('يجب تسجيل الدخول أولاً'), backgroundColor: Colors.red),
    );
    return;
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF121212),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, scrollController) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const Padding(
                padding: EdgeInsets.all(20),
                child: Text('مشاركة إلى مجموعة',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold))),
            Expanded(
              child: StableStreamBuilder<List<ChatRoomModel>>(
                stream: fs
                    .streamChatRooms(uid)
                    .map((rooms) =>
                        rooms.where((r) => r.isGroup).toList()),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.royalGold));
                  }
                  final groups = snap.data!;
                  if (groups.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('لا توجد مجموعات — أنشئ مجموعة من صفحة الدردشة أولاً',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white54)),
                      ),
                    );
                  }
                  return ListView.builder(
                    controller: scrollController,
                    itemCount: groups.length,
                    itemBuilder: (context, i) {
                      final g = groups[i];
                      final bool isSent = sentTo.contains(g.id);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.teal.withValues(alpha: 0.3),
                          child: const Icon(Icons.groups,
                              color: Colors.white),
                        ),
                        title: Text(g.groupName ?? 'مجموعة',
                            style: const TextStyle(color: Colors.white)),
                        subtitle: Text('${g.participants.length} عضو',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 12)),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  isSent ? Colors.grey : AppTheme.royalGold),
                          onPressed: isSent
                              ? null
                              : () async {
                                  try {
                                    await fs.sendMessage(
                                        g.id,
                                        MessageModel(
                                            id: '',
                                            senderId: uid,
                                            text: cardText,
                                            timestamp: DateTime.now(),
                                            type: MessageType.text));
                                    setModalState(() {
                                      sentTo.add(g.id);
                                    });
                                  } catch (e) {
                                    debugPrint('Share to group failed: $e');
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                        content: Text('فشل الإرسال: $e'),
                                        backgroundColor: Colors.red,
                                      ));
                                    }
                                  }
                                },
                          child: Text(isSent ? 'تم' : 'إرسال'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

extension StringExtension on String {
  String take(int n) => length <= n ? this : '${substring(0, n)}...';
}

class ImageViewer extends StatelessWidget {
  final String imageUrl;
  const ImageViewer({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.transparent,
          iconTheme: const IconThemeData(color: Colors.white)),
      body: Center(
          child: InteractiveViewer(
              child:
                  SmartCachedImage(imageUrl: imageUrl, fit: BoxFit.contain))),
    );
  }
}
