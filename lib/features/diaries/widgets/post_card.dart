import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/post_model.dart';
import '../../../app_theme.dart';
import '../../../services/firestore_service.dart';
import '../../../services/blocked_users_service.dart';
import '../../../services/user_settings_service.dart';
import '../../../widgets/royal_frame_widget.dart';
import '../../profile/user_details_view_page.dart';
import 'video_widget.dart';
import '../diaries_utils.dart';
import '../edit_post_page.dart';
import 'mention_text.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class PostCard extends StatefulWidget {
  final PostModel post;
  final String currentUid;
  final Function(String) onUpdate;

  const PostCard({
    super.key,
    required this.post,
    required this.currentUid,
    required this.onUpdate,
  });

  /// جلب إطارات الكتّاب دفعة واحدة (Cloud Function واحدة لكل 50 مستخدماً)
  /// لتفادي استدعاء شبكة منفصل لكل بطاقة منشور في القائمة.
  static Future<void> preloadAuthorFrames(
      FirestoreService service, List<String> authorIds) async {
    final missing = authorIds
        .where((id) =>
            id.isNotEmpty && !_PostCardState._frameCache.containsKey(id))
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    try {
      final profiles = await service.getPublicUserProfiles(missing);
      for (final id in missing) {
        final frame = profiles[id]?.currentFrame;
        _PostCardState._frameCache[id] =
            (frame != null && frame.isNotEmpty) ? frame : null;
      }
    } catch (_) {
      for (final id in missing) {
        _PostCardState._frameCache.putIfAbsent(id, () => null);
      }
    }
  }

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  final FirestoreService _firestoreService = FirestoreService();
  bool _isExpanded = false;
  String? _frameUrl;

  // كاش مشترك لإطارات الكُتّاب — يتجنب استدعاء الدالة لكل منشور
  static final Map<String, String?> _frameCache = {};

  @override
  void initState() {
    super.initState();
    _loadAuthorFrame();
  }

  Future<void> _loadAuthorFrame() async {
    final authorId = widget.post.authorId;
    if (authorId.isEmpty) return;
    if (_frameCache.containsKey(authorId)) {
      _frameUrl = _frameCache[authorId];
      if (mounted) setState(() {});
      return;
    }
    try {
      final user = await _firestoreService.getPublicUserProfile(authorId);
      final frame = user?.currentFrame;
      _frameCache[authorId] =
          (frame != null && frame.isNotEmpty) ? frame : null;
    } catch (_) {
      _frameCache[authorId] = null;
    }
    if (mounted) setState(() => _frameUrl = _frameCache[authorId]);
  }

  @override
  Widget build(BuildContext context) {
    final bool isLiked = widget.post.likes.contains(widget.currentUid);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: AppTheme.glassContainer(
        padding: const EdgeInsets.all(0),
        opacity: 0.1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              leading: GestureDetector(
                onTap: () => _navigateToUser(widget.post.authorId),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [AppTheme.royalGold, Colors.orangeAccent]),
                  ),
                  child: Builder(builder: (context) {
                    final Widget avatar = CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.black,
                      backgroundImage: widget.post.authorPic.isNotEmpty && Uri.tryParse(widget.post.authorPic)?.host.isNotEmpty == true
                          ? CachedNetworkImageProvider(widget.post.authorPic)
                          : null,
                      child: widget.post.authorPic.isEmpty ? const Icon(Icons.person, color: Colors.white24) : null,
                    );
                    if (_frameUrl != null && _frameUrl!.isNotEmpty) {
                      return RoyalFrameWidget(
                        frameUrl: _frameUrl,
                        size: 54,
                        child: avatar,
                      );
                    }
                    return avatar;
                  }),
                ),
              ),
              title: Text(widget.post.authorName,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: Text(formatPostDate(widget.post.createdAt),
                  style: const TextStyle(color: Colors.white38, fontSize: 11)),
              trailing: IconButton(
                icon: const Icon(Icons.more_horiz, color: Colors.white54),
                onPressed: () => _showPostOptions(context, widget.post),
              ),
            ),
            
            // Content Text
            if (widget.post.content.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onLongPress: () => _copyPostContent(widget.post.content),
                      child: _buildHashtagContent(widget.post.content),
                    ),
                    if (widget.post.content.length > 100 || '\n'.allMatches(widget.post.content).length >= 3)
                      GestureDetector(
                        onTap: () => setState(() => _isExpanded = !_isExpanded),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _isExpanded ? 'عرض أقل' : '... المزيد',
                            style: const TextStyle(color: AppTheme.royalGold, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

            // Media Section
            _buildMediaSection(context),

            // Interaction Info
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  if (widget.post.likes.isNotEmpty) ...[
                    const Icon(Icons.favorite, color: Colors.redAccent, size: 14),
                    const SizedBox(width: 4),
                    Text('${widget.post.likes.length}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    const Spacer(),
                  ],
                  if (widget.post.commentCount > 0)
                    Text('${widget.post.commentCount} تعليق', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),

            const Divider(color: Colors.white10, height: 1, indent: 12, endIndent: 12),

            // Action Buttons
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  _actionBtn(
                    isLiked ? Icons.favorite : Icons.favorite_border_rounded,
                    isLiked ? 'أعجبني' : 'إعجاب',
                    isLiked ? Colors.redAccent : Colors.white70,
                    () {
                      HapticFeedback.lightImpact();
                      _firestoreService.toggleLike(widget.post.id, widget.currentUid);
                    },
                  ),
                  _actionBtn(Icons.chat_bubble_outline_rounded, 'تعليق', Colors.white70, () => openCommentsSheet(context, widget.post)),
                  _actionBtn(Icons.share_outlined, 'مشاركة', Colors.white70, () => sharePostWithMedia(context, widget.post)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copyPostContent(String content) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ نص المنشور')),
    );
  }

  Widget _buildMediaSection(BuildContext context) {
    final Widget? media = _buildMediaWidget(context);
    final bool hasAudio = widget.post.audioUrl != null &&
        widget.post.audioUrl!.isNotEmpty;
    if (media == null && !hasAudio) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (media != null) media,
        if (hasAudio)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: _AudioPostPlayer(
              audioUrl: widget.post.audioUrl!,
              durationSeconds: widget.post.audioDuration ?? 0,
            ),
          ),
      ],
    );
  }

  Widget? _buildMediaWidget(BuildContext context) {
    if (widget.post.videoUrl != null && widget.post.videoUrl!.isNotEmpty) {
      return VideoWidget(
          videoUrl: widget.post.videoUrl!,
          thumbnailUrl: widget.post.imageUrl);
    } else if (widget.post.imageUrls != null && widget.post.imageUrls!.isNotEmpty) {
      return _buildFacebookStyleImages(context, widget.post.imageUrls!);
    } else if (widget.post.imageUrl != null && widget.post.imageUrl!.isNotEmpty) {
      return _buildImageSection(context, widget.post.imageUrl!);
    }
    return null;
  }

  // --- نظام عرض الصور المتطور (Facebook Style) ---
  Widget _buildFacebookStyleImages(BuildContext context, List<String> urls) {
    if (urls.isEmpty) return const SizedBox.shrink();
    if (urls.length == 1) return _buildImageSection(context, urls[0]);

    double height = 300; // ارتفاع ثابت للقسم البرمجي للصور

    if (urls.length == 2) {
      return SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(child: _buildSingleGridItem(urls[0])),
            const SizedBox(width: 2),
            Expanded(child: _buildSingleGridItem(urls[1])),
          ],
        ),
      );
    }

    if (urls.length == 3) {
      return SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(child: _buildSingleGridItem(urls[0])),
            const SizedBox(width: 2),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: _buildSingleGridItem(urls[1])),
                  const SizedBox(height: 2),
                  Expanded(child: _buildSingleGridItem(urls[2])),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 4 صور أو أكثر
    return SizedBox(
      height: height,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _buildSingleGridItem(urls[0])),
                const SizedBox(width: 2),
                Expanded(child: _buildSingleGridItem(urls[1])),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _buildSingleGridItem(urls[2])),
                const SizedBox(width: 2),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildSingleGridItem(urls[3]),
                      if (urls.length > 4)
                        Container(
                          color: Colors.black54,
                          child: Center(
                            child: Text(
                              '+${urls.length - 4}',
                              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSingleGridItem(String url) {
    final bool isValidUrl = url.isNotEmpty && Uri.tryParse(url)?.host.isNotEmpty == true;
    return GestureDetector(
      onTap: () => isValidUrl ? Navigator.push(context, MaterialPageRoute(builder: (_) => ImageViewer(imageUrl: url))) : null,
      child: isValidUrl 
        ? SmartCachedImage(
            imageUrl: url,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.cover,
            placeholder: (c, u) => Container(color: Colors.white10, child: const Center(child: CircularProgressIndicator(color: AppTheme.royalGold, strokeWidth: 1))),
            errorWidget: (c, u, e) => const Icon(Icons.error, color: Colors.white24),
          )
        : Container(color: Colors.white10, child: const Icon(Icons.broken_image, color: Colors.white24)),
    );
  }

  Widget _buildImageSection(BuildContext context, String url) {
    final bool isValidUrl = url.isNotEmpty && Uri.tryParse(url)?.host.isNotEmpty == true;
    return GestureDetector(
      onTap: () => isValidUrl ? Navigator.push(context, MaterialPageRoute(builder: (_) => ImageViewer(imageUrl: url))) : null,
      child: isValidUrl
        ? SmartCachedImage(
            imageUrl: url,
            width: double.infinity,
            fit: BoxFit.cover,
            placeholder: (c, u) => Container(height: 250, color: Colors.white10, child: const Center(child: CircularProgressIndicator(color: AppTheme.royalGold, strokeWidth: 2))),
            errorWidget: (c, u, e) => const Icon(Icons.error, color: Colors.white24),
          )
        : Container(height: 200, color: Colors.white10, child: const Icon(Icons.broken_image, color: Colors.white24)),
    );
  }

  Widget _actionBtn(IconData icon, String label, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHashtagContent(String content) {
    return MentionTagText(
      content,
      maxLines: _isExpanded ? 100 : 3,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
          color: Colors.white, fontSize: 14, height: 1.4, fontFamily: 'Cairo'),
      mentionColor: const Color(0xFFFF5C8A),
      tagColor: Colors.blueAccent,
    );
  }

  void _navigateToUser(String uid) async {
    try {
      final user = await _firestoreService.getPublicUserProfile(uid);
      if (user != null && mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => UserDetailsViewPage(user: user)));
      }
    } catch (e) {
      debugPrint('Error navigating to user: $e');
    }
  }

  void _showPostOptions(BuildContext context, PostModel post) async {
    final isOwner = post.authorId == widget.currentUid;
    final isBlocked = isOwner
        ? false
        : await UserSettingsService.isUserBlocked(post.authorId);
    if (!context.mounted) return;
    final res = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.share_outlined, color: Colors.white), title: const Text('مشاركة المنشور', style: TextStyle(color: Colors.white)), onTap: () => Navigator.pop(ctx, 'share')),
          ListTile(leading: const Icon(Icons.download_outlined, color: Colors.white), title: const Text('تحميل المنشور', style: TextStyle(color: Colors.white)), onTap: () => Navigator.pop(ctx, 'download')),
          if (!isOwner) ListTile(leading: const Icon(Icons.report_problem_outlined, color: Colors.orangeAccent), title: const Text('إبلاغ عن المنشور', style: TextStyle(color: Colors.orangeAccent)), onTap: () => Navigator.pop(ctx, 'report')),
          if (!isOwner) ListTile(
            leading: Icon(isBlocked ? Icons.lock_open_outlined : Icons.block_outlined, color: Colors.redAccent),
            title: Text(isBlocked ? 'إلغاء حظر ${post.authorName}' : 'حظر ${post.authorName}', style: const TextStyle(color: Colors.redAccent)),
            onTap: () => Navigator.pop(ctx, isBlocked ? 'unblock' : 'block'),
          ),
          if (isOwner) ListTile(leading: const Icon(Icons.edit_outlined, color: Colors.white), title: const Text('تعديل المنشور', style: TextStyle(color: Colors.white)), onTap: () => Navigator.pop(ctx, 'edit')),
          if (isOwner) ListTile(leading: const Icon(Icons.delete_forever_outlined, color: Colors.redAccent), title: const Text('حذف المنشور', style: TextStyle(color: Colors.redAccent)), onTap: () => Navigator.pop(ctx, 'delete')),
          const SizedBox(height: 10),
        ]),
      ),
    );

    if (res == 'share') sharePostWithMedia(context, post);
    if (res == 'download') downloadPostMedia(context, post);
    if (res == 'report') _reportPost(context, post);
    if (res == 'block' || res == 'unblock') {
      _toggleBlockAuthor(context, post, res == 'block');
    }
    if (res == 'edit') {
      if (context.mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => EditPostPage(post: post)));
      }
    }
    if (res == 'delete') _confirmDeletePost(context, post.id);
  }

  void _confirmDeletePost(BuildContext context, String postId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('حذف المنشور', style: TextStyle(color: Colors.white)),
        content: const Text('هل أنت متأكد من حذف هذا المنشور نهائياً؟', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(color: Colors.white38))),
          TextButton(onPressed: () async {
            await _firestoreService.deletePost(postId);
            if (context.mounted) Navigator.pop(ctx);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حذف المنشور')));
          }, child: const Text('حذف', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

  void _toggleBlockAuthor(BuildContext context, PostModel post, bool block) async {
    try {
      if (block) {
        await _firestoreService.blockUser(widget.currentUid, post.authorId);
      } else {
        await _firestoreService.unblockUser(widget.currentUid, post.authorId);
      }
      await BlockedUsersService.instance.refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(block
                ? 'تم حظر ${post.authorName} — لن يظهر محتواه لك بعد الآن 🚫'
                : 'تم إلغاء حظر ${post.authorName}')));
      }
    } catch (e) {
      debugPrint('Block toggle error: $e');
    }
  }

  void _reportPost(BuildContext context, PostModel post) async {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('إبلاغ عن محتوى غير لائق', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: reasonController,
          maxLines: 3,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'سبب الإبلاغ...',
            hintStyle: TextStyle(color: Colors.white24),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(color: Colors.white38))),
          TextButton(onPressed: () async {
            if (reasonController.text.trim().isEmpty) return;
            String reporterName = 'مستخدم';
            try {
              final data = await _firestoreService.getUserData(widget.currentUid);
              reporterName = data?['name']?.toString() ?? 'مستخدم';
            } catch (_) {}
            await FirebaseFirestore.instance.collection('reports').add({
              'type': 'post',
              'targetId': post.id,
              'targetName': post.authorName,
              'reason': reasonController.text.trim(),
              'reporterId': widget.currentUid,
              'reporterName': reporterName,
              'createdAt': FieldValue.serverTimestamp(),
              'status': 'new',
            });
            if (context.mounted) Navigator.pop(ctx);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال البلاغ للإدارة')));
          }, child: const Text('إرسال', style: TextStyle(color: AppTheme.royalGold))),
        ],
      ),
    );
  }
}

/// مشغّل صوت مبسّط للمنشورات الصوتية (يدعم المنشورات القديمة)
class _AudioPostPlayer extends StatefulWidget {
  final String audioUrl;
  final int durationSeconds;
  const _AudioPostPlayer({required this.audioUrl, required this.durationSeconds});

  @override
  State<_AudioPostPlayer> createState() => _AudioPostPlayerState();
}

class _AudioPostPlayerState extends State<_AudioPostPlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  bool _failed = false;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_isPlaying) {
      await _player.stop();
      if (mounted) setState(() => _isPlaying = false);
      return;
    }
    try {
      await _player.play(UrlSource(widget.audioUrl));
      if (mounted) setState(() => _isPlaying = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _fmt(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(Icons.error_outline, color: Colors.white38, size: 20),
          SizedBox(width: 8),
          Text('تعذر تشغيل المقطع الصوتي',
              style: TextStyle(color: Colors.white38, fontSize: 12)),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        GestureDetector(
          onTap: _toggle,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: AppTheme.royalGold,
              shape: BoxShape.circle,
            ),
            child: Icon(
              _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.black,
              size: 22,
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Icon(Icons.graphic_eq_rounded, color: Colors.white38, size: 22),
        const SizedBox(width: 8),
        Text(
          'مقطع صوتي • ${_fmt(widget.durationSeconds)}',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ]),
    );
  }
}
