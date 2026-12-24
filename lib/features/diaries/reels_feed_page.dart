import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:rxdart/rxdart.dart';

import '../../app_theme.dart';
import '../../models/reel_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/blocked_users_service.dart';
import '../../services/content_visibility_service.dart';
import '../profile/user_details_view_page.dart';
import '../../widgets/royal_frame_widget.dart';
import 'create_reel_page.dart';
import 'diaries_utils.dart';
import 'widgets/mention_text.dart';
import '../../widgets/social_autocomplete_field.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class ReelsFeedPage extends StatefulWidget {
  final int initialIndex;
  final String? authorId;
  final String? reelId;
  final String? focusCommentId;
  final bool savedOnly;

  const ReelsFeedPage({
    super.key,
    this.initialIndex = 0,
    this.authorId,
    this.reelId,
    this.focusCommentId,
    this.savedOnly = false,
  });

  @override
  State<ReelsFeedPage> createState() => _ReelsFeedPageState();
}

class _ReelsFeedPageState extends State<ReelsFeedPage> {
  final FirestoreService _firestore = FirestoreService();
  bool _followingFeed = false;
  String get _currentUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  // ترتيب عشوائي مستقر لعرض "الكل" — يُعاد الخلط فقط عند تغيّر مجموعة الريلز
  List<String>? _shuffledOrder;
  Set<String> _shuffledIds = const {};

  List<ReelModel> _orderForFeed(List<ReelModel> reels) {
    if (widget.authorId != null || widget.savedOnly) {
      return reels;
    } // ريلزات ناشر واحد أو المحفوظة تبقى متسلسلة
    final byId = {for (final r in reels) r.id: r};
    final ids = byId.keys.toSet();
    if (_shuffledOrder == null || !setEquals(ids, _shuffledIds)) {
      _shuffledIds = ids;
      _shuffledOrder = ids.toList()..shuffle();
    }
    return [
      for (final id in _shuffledOrder!)
        if (byId.containsKey(id)) byId[id]!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final reelsSource = widget.savedOnly
        ? (_currentUid.isEmpty
            ? Stream.value(const <ReelModel>[])
            : _firestore.streamSavedReels(_currentUid))
        : widget.authorId != null
        ? _firestore.streamReels(authorId: widget.authorId)
        : (_followingFeed
            ? (_currentUid.isEmpty
                ? Stream.value(const <ReelModel>[])
                : _firestore.streamUserData(_currentUid).switchMap((user) =>
                    _firestore.streamReelsFromAuthors({
                      _currentUid,
                      ...user.following,
                      ...user.friends
                    }.toList())))
            : _firestore.streamReels());
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(
              child: StableStreamBuilder<List<ReelModel>>(
                stream: ContentVisibilityService.instance.filterStream(
                  BlockedUsersService.instance.filterReels(reelsSource),
                  authorIdOf: (r) => r.authorId,
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.royalGold));
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'تعذر تحميل الريلز: ${snapshot.error}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    );
                  }

                  final reels = snapshot.data ?? const <ReelModel>[];
                  if (reels.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.video_library_outlined,
                                color: Colors.white38, size: 48),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            widget.savedOnly
                                ? 'لا توجد ريلزات محفوظة بعد'
                                : 'لا توجد ريلزات حصرية حتى الآن',
                            style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                                fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.savedOnly
                                ? 'احفظ أي ريلز من زر الحفظ ليظهر هنا'
                                : 'كن أول من ينشر ريلز يراه جميع الأصدقاء!',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 13),
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const CreateReelPage()),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('إنشاء ريلز جديد'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.royalGold,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24)),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final ordered = _orderForFeed(reels);
                  var startIndex = widget.initialIndex;
                  if (widget.reelId != null) {
                    final idx =
                        ordered.indexWhere((r) => r.id == widget.reelId);
                    if (idx >= 0) startIndex = idx;
                  }
                  return ReelsVerticalViewer(
                    key: ValueKey(
                        '${widget.authorId ?? 'feed'}-${widget.savedOnly}-$_followingFeed'),
                    reels: ordered,
                    initialIndex: startIndex,
                    firestore: _firestore,
                    focusCommentId: widget.focusCommentId,
                  );
                },
              ),
            ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 6,
              left: 10,
              right: 10,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded,
                        color: Colors.white, size: 22),
                    tooltip: 'رجوع',
                  ),
                  const Spacer(),
                  if (widget.authorId == null && !widget.savedOnly) ...[
                    _ReelFeedTab(
                      label: 'الكل',
                      selected: !_followingFeed,
                      onTap: () => setState(() => _followingFeed = false),
                    ),
                    const SizedBox(width: 22),
                    _ReelFeedTab(
                      label: 'أتابعه',
                      selected: _followingFeed,
                      onTap: () => setState(() => _followingFeed = true),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CreateReelPage()),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined,
                        color: Colors.white, size: 24),
                    tooltip: 'إنشاء ريلز',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReelsVerticalViewer extends StatefulWidget {
  final List<ReelModel> reels;
  final int initialIndex;
  final FirestoreService firestore;
  final String? focusCommentId;

  const ReelsVerticalViewer({
    super.key,
    required this.reels,
    this.initialIndex = 0,
    required this.firestore,
    this.focusCommentId,
  });

  @override
  State<ReelsVerticalViewer> createState() => _ReelsVerticalViewerState();
}

class _ReelsVerticalViewerState extends State<ReelsVerticalViewer>
    with TickerProviderStateMixin {
  late final PageController _pageController;
  final Map<String, VideoPlayerController> _videos = {};
  final Set<String> _ready = {};

  int _currentIndex = 0;
  bool _showHeartAnimation = false;
  Offset _doubleTapPosition = Offset.zero;
  late AnimationController _heartAnimController;

  // إطارات كتّاب الريلز — كاش محلي لتجنب الاستدعاء المتكرر
  final Map<String, String?> _authorFrames = {};
  final Set<String> _frameLoading = {};
  final Set<String> _following = {};
  StreamSubscription<UserModel>? _userSubscription;

  void _ensureAuthorFrame(String authorId) {
    if (authorId.isEmpty ||
        _authorFrames.containsKey(authorId) ||
        _frameLoading.contains(authorId)) {
      return;
    }
    _frameLoading.add(authorId);
    widget.firestore.getPublicUserProfile(authorId).then((user) {
      _authorFrames[authorId] =
          (user?.currentFrame?.isNotEmpty == true) ? user!.currentFrame : null;
      _frameLoading.remove(authorId);
      if (mounted) setState(() {});
    }).catchError((_) {
      _authorFrames[authorId] = null;
      _frameLoading.remove(authorId);
    });
  }

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.reels.length - 1);
    _pageController = PageController(initialPage: _currentIndex);

    _heartAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    if (_uid.isNotEmpty) {
      _userSubscription = widget.firestore.streamUserData(_uid).listen((user) {
        if (!mounted) return;
        setState(() {
          _following
            ..clear()
            ..addAll(user.following);
        });
      });
    }

    _prepareVideo(_currentIndex);
    if (_currentIndex + 1 < widget.reels.length) {
      _prepareVideo(_currentIndex + 1);
    }

    // فتح تعليقات الريلز المحدد تلقائياً عند القدوم من إشعار
    if (widget.focusCommentId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.reels.isNotEmpty) {
          _openComments(widget.reels[_currentIndex],
              focusCommentId: widget.focusCommentId);
        }
      });
    }
  }

  void _prepareVideo(int index) {
    if (index < 0 || index >= widget.reels.length) return;
    final reel = widget.reels[index];
    if (_videos.containsKey(reel.id)) {
      if (index == _currentIndex) _videos[reel.id]!.play();
      return;
    }

    final video = VideoPlayerController.networkUrl(Uri.parse(reel.videoUrl));
    _videos[reel.id] = video;
    video.setLooping(true);
    video.setVolume(1.0);
    video.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready.add(reel.id));
      if (_currentIndex == index) {
        video.play();
        if (_uid.isNotEmpty) widget.firestore.incrementReelView(reel.id, _uid);
      }
    }).catchError((e) {
      debugPrint('خطأ في تهيئة الفيديو ${reel.id}: $e');
    });
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
    for (var i = 0; i < widget.reels.length; i++) {
      final video = _videos[widget.reels[i].id];
      if (video == null) continue;
      if (i == index) {
        video.play();
      } else {
        video.pause();
      }
    }

    _prepareVideo(index);
    if (index + 1 < widget.reels.length) _prepareVideo(index + 1);
    if (index - 1 >= 0) _prepareVideo(index - 1);

    // تحرير ذاكرة الفيديوهات البعيدة — إبقاء الحالي والجارتين فقط
    for (var i = 0; i < widget.reels.length; i++) {
      if ((i - index).abs() > 1) {
        final evicted = _videos.remove(widget.reels[i].id);
        if (evicted != null) {
          _ready.remove(widget.reels[i].id);
          evicted.dispose();
        }
      }
    }

    final reel = widget.reels[index];
    if (_uid.isNotEmpty) widget.firestore.incrementReelView(reel.id, _uid);
  }

  Future<void> _toggleLike(ReelModel reel) async {
    if (_uid.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      reel.likes.contains(_uid)
          ? reel.likes.remove(_uid)
          : reel.likes.add(_uid);
    });
    await widget.firestore.toggleReelLike(reel.id, _uid);
  }

  void _triggerDoubleTapLike(ReelModel reel, TapDownDetails details) {
    _doubleTapPosition = details.localPosition;
    setState(() {
      _showHeartAnimation = true;
    });

    _heartAnimController.forward(from: 0.0).then((_) {
      if (mounted) {
        setState(() => _showHeartAnimation = false);
      }
    });

    if (!reel.likes.contains(_uid)) {
      _toggleLike(reel);
    } else {
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _toggleSave(ReelModel reel) async {
    if (_uid.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      reel.savedBy.contains(_uid)
          ? reel.savedBy.remove(_uid)
          : reel.savedBy.add(_uid);
    });
    await widget.firestore.toggleReelSave(reel.id, _uid);
  }

  Future<void> _toggleAuthorFollow(ReelModel reel) async {
    if (_uid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول لمتابعة الحسابات')),
      );
      return;
    }
    final wasFollowing = _following.contains(reel.authorId);
    setState(() {
      wasFollowing
          ? _following.remove(reel.authorId)
          : _following.add(reel.authorId);
    });
    try {
      await widget.firestore.setFollow(_uid, reel.authorId, !wasFollowing);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        wasFollowing
            ? _following.add(reel.authorId)
            : _following.remove(reel.authorId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذرت متابعة الحساب: $error')),
      );
    }
  }

  void _togglePlayPause(ReelModel reel) {
    final video = _videos[reel.id];
    if (video == null || !video.value.isInitialized) return;
    setState(() {
      video.value.isPlaying ? video.pause() : video.play();
    });
  }

  final Set<String> _mutedReels = {};

  void _toggleMute(ReelModel reel) {
    final video = _videos[reel.id];
    if (video == null) return;
    setState(() {
      if (_mutedReels.contains(reel.id)) {
        _mutedReels.remove(reel.id);
        video.setVolume(1.0);
      } else {
        _mutedReels.add(reel.id);
        video.setVolume(0.0);
      }
    });
  }

  Future<void> _share(ReelModel reel) async {
    await widget.firestore.incrementReelShare(reel.id);
    await shareReelWithMedia(context, reel);
  }

  /// نافذة قائمة المشاهدين — تظهر للأشخاص الذين شاهدوا الريلز
  void _showReelViewers(ReelModel reel) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.6,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.visibility_outlined,
                          color: AppTheme.royalGold, size: 20),
                      const SizedBox(width: 8),
                      Text('المشاهدون (${reel.viewers.length})',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const Divider(color: Colors.white10, height: 1),
                Expanded(
                  child: reel.viewers.isEmpty
                      ? const Center(
                          child: Text('لا يوجد مشاهدون بعد',
                              style: TextStyle(color: Colors.white38)),
                        )
                      : FutureBuilder<Map<String, UserModel>>(
                          future: widget.firestore
                              .getPublicUserProfiles(reel.viewers),
                          builder: (context, profilesSnap) {
                            if (profilesSnap.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.royalGold,
                                  ),
                                ),
                              );
                            }
                            final profiles = profilesSnap.data ?? {};
                            return ListView.builder(
                              itemCount: reel.viewers.length,
                              itemBuilder: (context, i) {
                                final viewerId = reel.viewers[i];
                                final viewer = profiles[viewerId];
                                if (viewer == null) {
                                  return const SizedBox(height: 56);
                                }
                                final hasPic = viewer.profilePic.isNotEmpty &&
                                    (Uri.tryParse(viewer.profilePic)
                                            ?.host
                                            .isNotEmpty ==
                                        true);
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundImage: hasPic
                                        ? CachedNetworkImageProvider(
                                            viewer.profilePic)
                                        : null,
                                    child: hasPic
                                        ? null
                                        : const Icon(Icons.person,
                                            color: Colors.white24),
                                  ),
                                  title: Text(viewer.name,
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 14)),
                                  subtitle: viewerId == _uid
                                      ? const Text('أنت',
                                          style: TextStyle(
                                              color: AppTheme.royalGold,
                                              fontSize: 11))
                                      : null,
                                  trailing: reel.likes.contains(viewerId)
                                      ? const Icon(Icons.favorite_rounded,
                                          color: Colors.redAccent, size: 18)
                                      : null,
                                  onTap: viewerId == _uid
                                      ? null
                                      : () {
                                          Navigator.pop(sheetContext);
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  UserDetailsViewPage(
                                                user: viewer,
                                              ),
                                            ),
                                          );
                                        },
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showMoreOptions(BuildContext context, ReelModel reel) {
    final isOwner = _uid == reel.authorId;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (isOwner)
              ListTile(
                leading:
                    const Icon(Icons.visibility_outlined, color: Colors.white),
                title: Text('عرض المشاهدين (${reel.viewers.length})',
                    style: const TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showReelViewers(reel);
                },
              ),
            ListTile(
              leading: const Icon(Icons.share_outlined, color: Colors.white),
              title: const Text('مشاركة الريلز',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _share(reel);
              },
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined, color: Colors.white),
              title: const Text('تحميل الريلز',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                downloadMedia(context, reel.videoUrl, isImage: false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_rounded, color: Colors.white),
              title: const Text('نسخ الرابط',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(
                    text: 'https://royaldur.app/reel/${reel.id}'));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('تم نسخ رابط الريلز بنجاح'),
                      backgroundColor: Colors.green),
                );
              },
            ),
            if (isOwner)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Colors.redAccent),
                title: const Text('حذف الريلز',
                    style: TextStyle(color: Colors.redAccent)),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDelete(context, reel);
                },
              ),
            if (!isOwner)
              ListTile(
                leading:
                    const Icon(Icons.flag_outlined, color: Colors.orangeAccent),
                title: const Text('إبلاغ عن محتوى غير لائق',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('تم استلام بلاغك وسوف يتم مراجعته'),
                        backgroundColor: Colors.orangeAccent),
                  );
                },
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, ReelModel reel) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('حذف الريلز', style: TextStyle(color: Colors.white)),
        content: const Text('هل أنت متأكد من رغبتك في حذف هذا الريلز نهائياً؟',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(dialogCtx);
              await widget.firestore.deleteReel(reel.id);
              if (mounted) {
                setState(
                    () => widget.reels.removeWhere((r) => r.id == reel.id));
                messenger.showSnackBar(
                  const SnackBar(
                      content: Text('تم حذف الريلز بنجاح'),
                      backgroundColor: Colors.green),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _userSubscription?.cancel();
    for (final video in _videos.values) {
      video.dispose();
    }
    _pageController.dispose();
    _heartAnimController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.of(context).padding;
    final bottomInset = mediaPadding.bottom;
    return PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      itemCount: widget.reels.length,
      onPageChanged: _onPageChanged,
      itemBuilder: (context, index) {
        final reel = widget.reels[index];
        _ensureAuthorFrame(reel.authorId);
        final video = _videos[reel.id];
        final isLiked = reel.likes.contains(_uid);
        final isSaved = reel.savedBy.contains(_uid);
        final isPlaying = video?.value.isPlaying ?? false;

        return GestureDetector(
          onTapDown: (details) => _triggerDoubleTapLike(reel, details),
          onTap: () => _togglePlayPause(reel),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Thumbnail Layer (shown before video loads)
              if (reel.thumbnailUrl != null && reel.thumbnailUrl!.isNotEmpty)
                Positioned.fill(
                  child: SmartCachedImage(
                    imageUrl: reel.thumbnailUrl!,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      color: Colors.black,
                      child: const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.royalGold, strokeWidth: 2.5),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: Colors.black,
                    ),
                  ),
                ),

              // Video Layer
              if (video != null && _ready.contains(reel.id))
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: video.value.size.width,
                    height: video.value.size.height,
                    child: VideoPlayer(video),
                  ),
                )
              else if (reel.thumbnailUrl == null || reel.thumbnailUrl!.isEmpty)
                const Center(
                  child: CircularProgressIndicator(
                      color: AppTheme.royalGold, strokeWidth: 2.5),
                ),

              // Gradient Overlay for readability (IG/FB Style)
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black45,
                        Colors.transparent,
                        Colors.black87,
                      ],
                      stops: [0.0, 0.5, 1.0],
                    ),
                  ),
                ),
              ),

              // Pause Overlay Indicator
              if (video != null && _ready.contains(reel.id) && !isPlaying)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: Colors.black45,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 54),
                  ),
                ),

              // Instagram Double Tap Heart Pop Animation
              if (_showHeartAnimation)
                Positioned(
                  left: _doubleTapPosition.dx - 45,
                  top: _doubleTapPosition.dy - 45,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.5, end: 1.4).animate(
                      CurvedAnimation(
                          parent: _heartAnimController,
                          curve: Curves.elasticOut),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.redAccent,
                      size: 90,
                    ),
                  ),
                ),

              // Bottom Left Info Area (Author, Caption, Audio Ticker)
              Positioned(
                left: 14,
                right: 76,
                bottom: 18 + bottomInset,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Author Profile Header
                    GestureDetector(
                      onTap: () async {
                        try {
                          final navigator = Navigator.of(context);
                          final user = await widget.firestore
                              .getPublicUserProfile(reel.authorId);
                          if (user == null) return;
                          navigator.push(
                            MaterialPageRoute(
                                builder: (_) =>
                                    UserDetailsViewPage(user: user)),
                          );
                        } catch (e) {
                          debugPrint('تعذر فتح الصفحة الشخصية: $e');
                        }
                      },
                      child: Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      AppTheme.royalGold,
                                      Colors.orangeAccent,
                                      Colors.pinkAccent
                                    ],
                                  ),
                                ),
                                child: Builder(builder: (context) {
                                  final frame = _authorFrames[reel.authorId];
                                  final Widget avatar = CircleAvatar(
                                    radius: 18,
                                    backgroundColor: Colors.black,
                                    backgroundImage: reel.authorPic.isNotEmpty
                                        ? CachedNetworkImageProvider(
                                            reel.authorPic)
                                        : null,
                                    child: reel.authorPic.isEmpty
                                        ? const Icon(Icons.person,
                                            color: Colors.white70, size: 20)
                                        : null,
                                  );
                                  if (frame != null && frame.isNotEmpty) {
                                    return RoyalFrameWidget(
                                      frameUrl: frame,
                                      size: 48,
                                      child: avatar,
                                    );
                                  }
                                  return avatar;
                                }),
                              ),
                              if (reel.authorId != _uid)
                                Positioned(
                                  bottom: -5,
                                  child: GestureDetector(
                                    onTap: () => _toggleAuthorFollow(reel),
                                    child: Container(
                                      width: 21,
                                      height: 21,
                                      decoration: BoxDecoration(
                                        color:
                                            _following.contains(reel.authorId)
                                                ? Colors.white
                                                : const Color(0xFFFF2D55),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.black, width: 1.5),
                                      ),
                                      child: Icon(
                                        _following.contains(reel.authorId)
                                            ? Icons.check_rounded
                                            : Icons.add_rounded,
                                        color:
                                            _following.contains(reel.authorId)
                                                ? Colors.black
                                                : Colors.white,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    reel.authorName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                if (reel.isVip) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.verified_rounded,
                                      color: AppTheme.royalGold, size: 16),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (reel.caption.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      MentionTagText(
                        reel.caption,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13.5, height: 1.4),
                      ),
                    ],

                    const SizedBox(height: 10),

                    // Music / Audio Ticker (IG/FB Style)
                    Row(
                      children: [
                        const Icon(Icons.music_note_rounded,
                            color: Colors.white70, size: 15),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'الصوت الأصلي - ${reel.authorName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => _showReelViewers(reel),
                          child: Text(
                            '${reel.viewCount} مشاهدة',
                            style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                decoration: TextDecoration.underline,
                                decorationColor: Colors.white30),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Right Action Buttons (Instagram / Facebook Reel Style)
              Positioned(
                right: 10,
                bottom: 18 + bottomInset,
                width: 60,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Like Action
                    _ReelActionButton(
                      icon: isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: _formatCount(reel.likes.length),
                      color: isLiked ? Colors.redAccent : Colors.white,
                      onTap: () => _toggleLike(reel),
                    ),
                    const SizedBox(height: 16),

                    // Comment Action
                    _ReelActionButton(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: _formatCount(reel.commentCount),
                      color: Colors.white,
                      onTap: () => _openComments(reel),
                    ),
                    const SizedBox(height: 16),

                    // Share Action
                    _ReelActionButton(
                      icon: Icons.send_rounded,
                      label: _formatCount(reel.shareCount),
                      color: Colors.white,
                      onTap: () => _share(reel),
                    ),
                    const SizedBox(height: 16),

                    // Save / Bookmark Action
                    _ReelActionButton(
                      icon: isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      label: 'حفظ',
                      color: isSaved ? AppTheme.royalGold : Colors.white,
                      onTap: () => _toggleSave(reel),
                    ),
                    const SizedBox(height: 16),

                    // More Options
                    _ReelActionButton(
                      icon: Icons.more_horiz_rounded,
                      label: 'المزيد',
                      color: Colors.white,
                      onTap: () => _showMoreOptions(context, reel),
                    ),
                    const SizedBox(height: 16),

                    // Mute / Unmute Button
                    GestureDetector(
                      onTap: () => _toggleMute(reel),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24, width: 1),
                        ),
                        child: Icon(
                          _mutedReels.contains(reel.id)
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom Progress Bar
              if (video != null && video.value.isInitialized)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottomInset,
                  child: ValueListenableBuilder(
                    valueListenable: video,
                    builder: (context, VideoPlayerValue value, child) {
                      final duration = value.duration.inMilliseconds;
                      final position = value.position.inMilliseconds;
                      final progress = (duration > 0)
                          ? (position / duration).clamp(0.0, 1.0)
                          : 0.0;
                      return LinearProgressIndicator(
                        value: progress,
                        minHeight: 2.5,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppTheme.royalGold),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _formatCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}k';
    return '$count';
  }

  void _openComments(ReelModel reel, {String? focusCommentId}) {
    final controller = TextEditingController();
    String? replyingToId;
    String? replyingToName;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
            final navInset = MediaQuery.of(context).padding.bottom;
            return Padding(
              padding: EdgeInsets.only(
                bottom: keyboardInset > 0 ? keyboardInset : navInset,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.72,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Text(
                        'تعليقات الريلز',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 1),
                    Expanded(
                      child: StableStreamBuilder<List<Map<String, dynamic>>>(
                        stream: widget.firestore.streamReelComments(reel.id),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return const Center(
                                child: CircularProgressIndicator(
                                    color: AppTheme.royalGold));
                          }
                          final allComments =
                              snapshot.data ?? const <Map<String, dynamic>>[];

                          // فصل التعليقات الأساسية عن الردود
                          final mainComments = allComments
                              .where((c) => c['parentId'] == null)
                              .toList();

                          if (mainComments.isEmpty) {
                            return const Center(
                              child: Text(
                                  'لا توجد تعليقات بعد. كن أول من يعلق!',
                                  style: TextStyle(color: Colors.white38)),
                            );
                          }

                          return ListView.builder(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            itemCount: mainComments.length,
                            itemBuilder: (context, index) {
                              final cm = mainComments[index];
                              final commentId = cm['id']?.toString() ?? '';
                              final replies = allComments
                                  .where((c) =>
                                      c['parentId']?.toString() == commentId)
                                  .toList();

                              void onReply(String id, String name) {
                                setSheetState(() {
                                  replyingToId = id;
                                  replyingToName = name;
                                });
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildReelCommentItem(
                                    context,
                                    reel,
                                    cm,
                                    onReply: onReply,
                                    highlight:
                                        cm['id']?.toString() == focusCommentId,
                                  ),
                                  if (replies.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 34),
                                      child: Column(
                                        children: replies
                                            .map((reply) =>
                                                _buildReelCommentItem(
                                                  context,
                                                  reel,
                                                  reply,
                                                  onReply: onReply,
                                                  isReply: true,
                                                  highlight:
                                                      reply['id']?.toString() ==
                                                          focusCommentId,
                                                ))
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
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      decoration: const BoxDecoration(
                        color: Color(0xFF1E1E1E),
                        border: Border(top: BorderSide(color: Colors.white10)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (replyingToName != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  const Icon(Icons.reply,
                                      color: AppTheme.royalGold, size: 16),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      'الرد على $replyingToName',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: AppTheme.royalGold,
                                          fontSize: 12),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => setSheetState(() {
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
                            children: [
                              Expanded(
                                child: SocialAutocompleteField(
                                  controller: controller,
                                  maxLines: null,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: InputDecoration(
                                    hintText: replyingToName != null
                                        ? 'اكتب رداً لـ $replyingToName...'
                                        : 'أضف تعليقاً لـ ${reel.authorName}...',
                                    hintStyle: const TextStyle(
                                        color: Colors.white38, fontSize: 13),
                                    filled: true,
                                    fillColor: const Color(0xFF282828),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(24),
                                      borderSide: BorderSide.none,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              IconButton.filled(
                                onPressed: () async {
                                  final text = controller.text.trim();
                                  if (text.isEmpty) return;
                                  final user = await widget.firestore
                                      .streamUserData(_uid)
                                      .first;
                                  await widget.firestore.addReelComment(
                                    reel.id,
                                    _uid,
                                    user.name,
                                    user.profilePic,
                                    text,
                                    parentId: replyingToId,
                                    replyToName: replyingToName,
                                  );
                                  controller.clear();
                                  setSheetState(() {
                                    replyingToId = null;
                                    replyingToName = null;
                                  });
                                },
                                style: IconButton.styleFrom(
                                  backgroundColor: AppTheme.royalGold,
                                  foregroundColor: Colors.black,
                                ),
                                icon: const Icon(Icons.send_rounded, size: 20),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildReelCommentItem(
    BuildContext context,
    ReelModel reel,
    Map<String, dynamic> cm, {
    required void Function(String id, String name) onReply,
    bool isReply = false,
    bool highlight = false,
  }) {
    final commentId = cm['id']?.toString() ?? '';
    final userId = cm['userId']?.toString() ?? '';
    final userPic = cm['userPic']?.toString() ?? '';
    final userName = cm['userName']?.toString() ?? 'مستخدم';
    final text = cm['text']?.toString() ?? '';
    final replyToName = cm['replyToName']?.toString();
    final isMe = userId == _uid;
    final isReelOwner = _uid == reel.authorId;
    final canDelete = isMe || isReelOwner;
    final likes = List<String>.from(cm['likes'] ?? const []);
    final isLiked = likes.contains(_uid);
    // الردود تُربط دائماً بالتعليق الرئيسي حتى لو كان الرد على رد
    final replyTargetId =
        isReply ? (cm['parentId']?.toString() ?? commentId) : commentId;

    return Padding(
      padding: EdgeInsets.only(bottom: isReply ? 10 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: isReply ? 14 : 18,
            backgroundColor: Colors.white12,
            backgroundImage:
                userPic.isNotEmpty ? CachedNetworkImageProvider(userPic) : null,
            child: userPic.isEmpty
                ? Icon(Icons.person,
                    color: Colors.white70, size: isReply ? 14 : 18)
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color:
                        Colors.white.withValues(alpha: isReply ? 0.04 : 0.07),
                    borderRadius: BorderRadius.circular(14),
                    border: highlight
                        ? Border.all(color: AppTheme.royalGold, width: 1.5)
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.royalGold,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          if (canDelete) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () =>
                                  _confirmDeleteReelComment(reel, commentId),
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(Icons.delete_outline_rounded,
                                    color: Colors.white38, size: 16),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (replyToName != null && replyToName.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 2),
                          child: Text(
                            '@$replyToName',
                            style: const TextStyle(
                                color: Colors.blueAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      MentionTagText(
                        text,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    GestureDetector(
                      onTap: _uid.isEmpty
                          ? null
                          : () => widget.firestore
                              .toggleReelCommentLike(reel.id, commentId, _uid),
                      child: Row(
                        children: [
                          Icon(
                            isLiked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: isLiked ? Colors.redAccent : Colors.white38,
                            size: 20,
                          ),
                          if (likes.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Text(
                              '${likes.length}',
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    GestureDetector(
                      onTap: () => onReply(replyTargetId, userName),
                      child: const Text(
                        'رد',
                        style: TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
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
  }

  Future<void> _confirmDeleteReelComment(
      ReelModel reel, String commentId) async {
    if (commentId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('حذف التعليق', style: TextStyle(color: Colors.white)),
        content: const Text('هل تريد حذف هذا التعليق؟',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.firestore.deleteReelComment(reel.id, commentId);
    }
  }
}

class _ReelFeedTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ReelFeedTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 16,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 7),
            Container(
              width: selected ? 28 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReelActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  const _ReelActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Colors.black45,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
