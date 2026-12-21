import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/post_model.dart';
import '../../models/privacy_model.dart';
import '../../services/firestore_service.dart';
import '../../services/content_visibility_service.dart';
import '../../app_theme.dart';
import 'diaries_utils.dart';
import 'widgets/post_card.dart';

class SinglePostPage extends StatefulWidget {
  final String postId;
  final String? focusCommentId;
  const SinglePostPage({super.key, required this.postId, this.focusCommentId});

  @override
  State<SinglePostPage> createState() => _SinglePostPageState();
}

class _SinglePostPageState extends State<SinglePostPage> {
  bool _commentsSheetOpened = false;

  void _maybeOpenComments(PostModel post) {
    final focusId = widget.focusCommentId;
    if (focusId == null || _commentsSheetOpened) return;
    _commentsSheetOpened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        openCommentsSheet(context, post, focusCommentId: focusId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final FirestoreService fs = FirestoreService();
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF121212),
        elevation: 0,
        title: const Text('المنشور', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true,
      ),
      body: FutureBuilder<PostModel?>(
        future: () async {
          final post = await fs.getPostById(widget.postId);
          if (post == null) return null;
          final canView = await ContentVisibilityService.instance.canView(
            post.authorId,
            isPublicContent: post.privacy == PrivacyLevel.public,
          );
          return canView ? post : null;
        }(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.royalGold));
          }
          if (!snapshot.hasData || snapshot.data == null) {
            return const Center(child: Text('عذراً، هذا المنشور غير موجود أو تم حذفه.', style: TextStyle(color: Colors.white54)));
          }

          final post = snapshot.data!;
          _maybeOpenComments(post);
          return SingleChildScrollView(
            child: PostCard(
              post: post,
              currentUid: currentUid,
              onUpdate: (_) {}, // لا نحتاج للتحديث هنا في صفحة العرض المفرد
            ),
          );
        },
      ),
    );
  }
}
