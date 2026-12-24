import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/post_model.dart';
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
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF121212),
        elevation: 0,
        title: const Text('المنشور', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('posts')
            .doc(widget.postId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.royalGold));
          }
          final doc = snapshot.data;
          if (doc == null || !doc.exists) {
            return const Center(child: Text('عذراً، هذا المنشور غير موجود أو تم حذفه.', style: TextStyle(color: Colors.white54)));
          }
          final post = PostModel.fromMap(doc.data()!, doc.id);
          _maybeOpenComments(post);
          return FutureBuilder<bool>(
            future: ContentVisibilityService.instance.canView(post.authorId),
            builder: (context, visSnap) {
              if (visSnap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: AppTheme.royalGold));
              }
              if (visSnap.data != true) {
                return const Center(child: Text('ليس لديك صلاحية لعرض هذا المنشور.', style: TextStyle(color: Colors.white54)));
              }
              return SingleChildScrollView(
                child: PostCard(
                  post: post,
                  currentUid: currentUid,
                  onUpdate: (_) {},
                ),
              );
            },
          );
        },
      ),
    );
  }
}
