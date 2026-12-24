import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'dart:async';
import 'dart:io';

import '../../services/firestore_service.dart';
import '../../services/blocked_users_service.dart';
import '../../services/content_visibility_service.dart';
import '../../services/storage_service.dart';
import '../../services/localization_service.dart';
import '../../models/post_model.dart';
import '../../models/story_model.dart';
import '../../models/reel_model.dart';
import '../../models/user_model.dart';
import '../../app_theme.dart';
import 'create_post_page.dart';
import 'create_reel_page.dart';
import 'archived_stories_page.dart';
import 'reels_feed_page.dart';
import 'story_viewer.dart';
import 'story_filters.dart';
import 'widgets/post_card.dart';
import 'widgets/story_card.dart';

import '../../theme/design_tokens.dart';
import '../../theme/reusable_widgets.dart';
import '../../widgets/feature_lock_wrapper.dart';
import '../../widgets/royal_native_ad_card.dart';
import '../../widgets/social_autocomplete_field.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class DiariesPage extends StatefulWidget {
  const DiariesPage({super.key});

  @override
  State<DiariesPage> createState() => _DiariesPageState();
}

class _DiariesPageState extends State<DiariesPage> with TickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  late TabController _tabController;

  UserModel? _cachedMe;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    unawaited(BlockedUsersService.instance.ensureLoaded());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final trans = Translations.of(context);
    final isEn = trans.locale.languageCode == 'en';

    return FeatureLockWrapper(
      lockField: 'isMomentsLocked',
      child: Scaffold(
        backgroundColor: Colors.black,
        body: AppTheme.background(
          child: StableStreamBuilder<dynamic>(
            stream: _firestoreService.streamUserData(currentUid),
            builder: (ctx, userSnap) {
              final me = userSnap.hasData
                  ? userSnap.data
                  : _cachedMe;
              if (userSnap.hasData) {
                _cachedMe = userSnap.data as UserModel?;
              }
              final following = (me is UserModel
                      ? me.following
                      : const <String>[])
                  .cast<String>();
              final friends = (me is UserModel
                      ? me.friends
                      : const <String>[])
                  .cast<String>();

              final feedAuthors = _cachedMe == null && !userSnap.hasData
                  ? <String>[currentUid]
                  : <String>{currentUid, ...following, ...friends}
                      .where((uid) => !BlockedUsersService.instance.blockedUids.contains(uid))
                      .toList();

              return NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    SliverAppBar(
                      pinned: true,
                      floating: true,
                      snap: true,
                      backgroundColor: const Color(0xFF121212).withValues(alpha: 0.9),
                      elevation: 0,
                      title: Text(
                        trans.get('diaries'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),
                      centerTitle: true,
                      actions: [
                        IconButton(
                          icon: const Icon(
                            Icons.bookmark_border,
                            color: Colors.white,
                            size: 24,
                          ),
                          tooltip: 'القصص المحفوظة',
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ArchivedStoriesPage()),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.add_box_outlined,
                            color: Colors.white,
                            size: 26,
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const CreatePostPage()),
                          ),
                        ),
                      ],
                      bottom: TabBar(
                        controller: _tabController,
                        tabs: [
                          Tab(text: isEn ? 'Feed' : 'آخر الأخبار'),
                          Tab(text: isEn ? 'My Posts' : 'يومياتي'),
                        ],
                        indicatorColor: DesignTokens.primaryGold,
                        indicatorWeight: 3,
                        labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        unselectedLabelColor: Colors.white38,
                      ),
                    ),
                  ];
                },
                body: TabBarView(
                  controller: _tabController,
                  children: [
                    _PostsListTabView(
                      key: const PageStorageKey('feed_posts'),
                      currentUid: currentUid,
                      authorIds: feedAuthors,
                      onRefresh: _onRefresh,
                      firestoreService: _firestoreService,
                      isFeed: true,
                    ),
                    _PostsListTabView(
                      key: const PageStorageKey('my_posts'),
                      currentUid: currentUid,
                      authorIds: [currentUid],
                      onRefresh: _onRefresh,
                      firestoreService: _firestoreService,
                      isFeed: false,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PostsListTabView extends StatefulWidget {
  final String currentUid;
  final List<String> authorIds;
  final Future<void> Function() onRefresh;
  final FirestoreService firestoreService;
  final bool isFeed;

  const _PostsListTabView({
    super.key,
    required this.currentUid,
    required this.authorIds,
    required this.onRefresh,
    required this.firestoreService,
    required this.isFeed,
  });

  @override
  State<_PostsListTabView> createState() => _PostsListTabViewState();
}

class _PostsListTabViewState extends State<_PostsListTabView> with AutomaticKeepAliveClientMixin {
  final ImagePicker _picker = ImagePicker();
  String _framesKey = '';

  @override
  bool get wantKeepAlive => true;

  /// تسخين كاش إطارات الكتّاب دفعة واحدة عند تغيّر قائمة المنشورات،
  /// حتى لا تستدعي كل بطاقة منشور Cloud Function riêngاً.
  void _preloadFrames(List<PostModel> posts) {
    final ids = posts
        .map((p) => p.authorId)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final key = ids.join(',');
    if (key == _framesKey) return;
    _framesKey = key;
    unawaited(PostCard.preloadAuthorFrames(widget.firestoreService, ids));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return StableStreamBuilder<List<PostModel>>(
      stream: BlockedUsersService.instance
          .filterPosts(
          widget.firestoreService.streamPostsFromAuthors(
              widget.authorIds
                  .where((uid) =>
                      !BlockedUsersService.instance.blockedUids.contains(uid))
                  .toList(),
              perBatchLimit: widget.isFeed ? 30 : 200)),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const RoyalShimmerList(itemCount: 3, itemHeight: 350);
        }
        final posts = snapshot.data ?? [];
        _preloadFrames(posts);

        return RefreshIndicator(
          onRefresh: widget.onRefresh,
          color: DesignTokens.primaryGold,
          backgroundColor: const Color(0xFF121212),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              if (widget.isFeed)
                SliverToBoxAdapter(
                  child: _StoriesSection(
                    firestoreService: widget.firestoreService,
                    authorIds: widget.authorIds,
                    onAddStory: () => _showAddStoryOptions(context, Translations.of(context)),
                  ),
                ),
                if (widget.isFeed) ...[
                  SliverToBoxAdapter(
                    child: _DiaryComposer(onTap: () => _openCreatePost(context)),
                  ),
                  SliverToBoxAdapter(
                    child: _ReelsSection(
                      firestoreService: widget.firestoreService,
                      authorIds: widget.authorIds,
                      onCreateReel: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CreateReelPage()),
                      ),
                      onOpenReelsAt: (initialIndex) => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ReelsFeedPage(initialIndex: initialIndex)),
                      ),
                    ),
                  ),
                ],
              if (posts.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.auto_awesome_motion_outlined,
                          size: 60,
                          color: Colors.white10,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          widget.isFeed ? 'لا توجد منشورات في آخر الأخبار' : 'لم تنشر أي يوميات بعد',
                          style: const TextStyle(color: Colors.white24, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 100),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        const int adInterval = 3;
                        // إدراج إعلان بعد كل 3 منشورات بشكل ديناميكي
                        final isAd = index > 0 && (index + 1) % (adInterval + 1) == 0;

                        if (isAd) {
                          return RoyalNativeAdCard(
                            key: ValueKey('ad_diaries_$index'),
                          );
                        }

                        // حساب الفهرس الحقيقي للمنشور بعد خصم الإعلانات
                        final postIndex = index - (index + 1) ~/ (adInterval + 1);
                        if (postIndex >= posts.length) return const SizedBox.shrink();

                        final post = posts[postIndex];
                        return PostCard(
                          post: post,
                          currentUid: widget.currentUid,
                          onUpdate: (_) => setState(() {}),
                        );
                      },
                      childCount: posts.isEmpty ? 0 : posts.length + (posts.length) ~/ 3,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _openCreatePost(BuildContext context, {bool startWithVideoPicker = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreatePostPage(startWithVideoPicker: startWithVideoPicker),
      ),
    );
  }

  void _showAddStoryOptions(BuildContext context, Translations trans) async {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A050E), // Match app theme
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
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
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'إضافة قصة جديدة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined, color: Colors.green),
              title: const Text('صورة من المعرض', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _handleStoryAction(ImageSource.gallery, false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined, color: Colors.blue),
              title: const Text('فيديو من المعرض', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _handleStoryAction(ImageSource.gallery, true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: Colors.orange),
              title: const Text('التقاط صورة بالكاميرا', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _handleStoryAction(ImageSource.camera, false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam_rounded, color: Colors.deepOrange),
              title: const Text('التقاط فيديو بالكاميرا', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _handleStoryAction(ImageSource.camera, true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.text_fields, color: Colors.purple),
              title: const Text('قصة نصية فقط', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _showTextStoryDialog(context);
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _handleStoryAction(ImageSource source, bool isVideo) async {
    try {
      final XFile? file = isVideo ? await _picker.pickVideo(source: source) : await _picker.pickImage(source: source);
      if (file == null) return;

      if (!mounted) return;

      // إذا كانت صورة، نعرض خيارات الفلتر
      if (!isVideo) {
        await _showFilterOptions(context, file);
      } else {
        // الفيديو يرفع مباشرة بدون فلتر
        await _uploadStory(file, true, null);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<void> _showFilterOptions(BuildContext context, dynamic imageFile) async {
    const filters = kStoryFilterOptions;
    int selected = 0;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(25))),
      builder:(sheetContext)=>StatefulBuilder(
        builder:(modalContext,setModalState){
          final filter=filters[selected].filter;
          return Container(
            height:MediaQuery.sizeOf(modalContext).height*.72,
            padding:EdgeInsets.fromLTRB(20,20,20,MediaQuery.paddingOf(modalContext).bottom+20),
            child:Column(children:[
              const Text('اختر فلتر للصورة',style:TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)),
              const SizedBox(height:16),
              Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(16),child:filter==null?_buildImageWidget(imageFile):ColorFiltered(colorFilter:filter,child:_buildImageWidget(imageFile)))),
              const SizedBox(height:14),
              SizedBox(height:78,child:ListView.builder(scrollDirection:Axis.horizontal,itemCount:filters.length,itemBuilder:(context,index)=>GestureDetector(onTap:()=>setModalState(()=>selected=index),child:Container(width:74,margin:const EdgeInsets.symmetric(horizontal:6),decoration:BoxDecoration(borderRadius:BorderRadius.circular(12),border:Border.all(color:selected==index?AppTheme.royalGold:Colors.white24,width:selected==index?3:1)),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Container(width:38,height:38,decoration:BoxDecoration(color:filters[index].color,shape:BoxShape.circle)),const SizedBox(height:5),Text(filters[index].name,style:TextStyle(color:selected==index?AppTheme.royalGold:Colors.white70,fontSize:10))])))),),
              const SizedBox(height:14),
              Row(children:[Expanded(child:OutlinedButton(onPressed:()=>Navigator.pop(sheetContext),child:const Text('إلغاء'))),const SizedBox(width:12),Expanded(child:ElevatedButton(onPressed:(){Navigator.pop(sheetContext);_uploadStory(imageFile,false,filters[selected].id);},style:ElevatedButton.styleFrom(backgroundColor:AppTheme.royalGold,foregroundColor:Colors.black),child:const Text('نشر')))]),
            ]),
          );
        },
      ),
    );
  }

  Future<void> _uploadStory(XFile file, bool isVideo, String? filterId) async {
    try {
      if (!mounted) return;

      // التحقق من تسجيل الدخول
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('يجب تسجيل الدخول لنشر قصة'), backgroundColor: Colors.redAccent),
          );
        }
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جاري رفع القصة... ⏳'), backgroundColor: DesignTokens.primaryGold),
      );

      final uid = currentUser.uid;

      // الحصول على بيانات المستخدم مع معالجة الأخطاء
      UserModel? userData;
      try {
        userData = await widget.firestoreService.streamUserData(uid).first;
      } catch (e) {
        debugPrint('خطأ في الحصول على بيانات المستخدم: $e');
        // استخدام بيانات افتراضية في حالة الخطأ
        userData = UserModel(
          uid: uid,
          royalId: uid.substring(0, 8),
          name: 'مستخدم',
          email: '',
        );
      }

      String? url;
      String? storagePath;
      try {
        if (isVideo) {
          final result = await StorageService.uploadStoryVideoWithPath(file);
          url = result['url'];
          storagePath = result['path'];
        } else {
          final result = await StorageService.uploadStoryImageWithPath(file);
          url = result['url'];
          storagePath = result['path'];
        }
      } catch (e) {
        debugPrint('خطأ في رفع الملف: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('فشل رفع الملف: $e'), backgroundColor: Colors.redAccent),
          );
        }
        return;
      }

      // حفظ معرّف الفلتر ليُطبَّق عند عرض القصة
      String? filterData;
      if (filterId != null && filterId != 'none') {
        filterData = filterId;
      }

      try {
        await widget.firestoreService.addStory(
          userId: uid,
          userName: userData.name,
          userPic: userData.profilePic,
          imageUrl: isVideo ? null : url,
          videoUrl: isVideo ? url : null,
          imageStoragePath: isVideo ? null : storagePath,
          videoStoragePath: isVideo ? storagePath : null,
          storyFilter: filterData,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم نشر القصة بنجاح! 🎉'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        debugPrint('خطأ في حفظ القصة في Firestore: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('فشل حفظ القصة: $e'), backgroundColor: Colors.redAccent),
          );
        }
      }
    } catch (e) {
      debugPrint('خطأ عام في رفع القصة: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  /// بناء ويدجت الصورة المناسبة للمنصة (ويب/موبايل)
  Widget _buildImageWidget(dynamic imageFile) {
    if (kIsWeb && imageFile is XFile) {
      return SmartNetworkImage(
        imageFile.path,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Center(
            child: Icon(Icons.error, color: Colors.red),
          );
        },
      );
    } else if (imageFile is XFile) {
      return Image.file(
        File(imageFile.path),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Center(
            child: Icon(Icons.error, color: Colors.red),
          );
        },
      );
    } else if (imageFile is File) {
      return Image.file(
        imageFile,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Center(
            child: Icon(Icons.error, color: Colors.red),
          );
        },
      );
    } else {
      return const Center(
        child: Icon(Icons.image_not_supported, color: Colors.grey),
      );
    }
  }

  Future<void> _showTextStoryDialog(BuildContext context) async {
    final TextEditingController textController = TextEditingController();
    final List<Color> backgroundColors = [
      const Color(0xFF833AB4),
      const Color(0xFFE1306C),
      const Color(0xFFF77737),
      const Color(0xFF25D366),
      const Color(0xFF1DA1F2),
      const Color(0xFF000000),
    ];
    int selectedColorIndex = 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          backgroundColor: const Color(0xFF1A1A1A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('قصة نصية', style: TextStyle(color: Colors.white, fontSize: 18)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SocialAutocompleteField(
                controller: textController,
                maxLines: 5,
                maxLength: 200,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: const InputDecoration(
                  hintText: 'اكتب نص قصتك هنا...',
                  hintStyle: TextStyle(color: Colors.white24),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              const Text('اختر لون الخلفية', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: List.generate(backgroundColors.length, (index) {
                  return GestureDetector(
                    onTap: () => setDialogState(() => selectedColorIndex = index),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: backgroundColors[index],
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selectedColorIndex == index ? Colors.white : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(color: Colors.white38)),
            ),
            TextButton(
              onPressed: () async {
                if (textController.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                await _uploadTextStory(
                  textController.text.trim(),
                  backgroundColors[selectedColorIndex],
                );
              },
              child: const Text('نشر', style: TextStyle(color: AppTheme.royalGold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadTextStory(String text, Color backgroundColor) async {
    try {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جاري نشر القصة... ⏳'), backgroundColor: DesignTokens.primaryGold),
      );

      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final userData = await widget.firestoreService.streamUserData(uid).first;

      // إنشاء صورة من النص والخلفية
      // سنقوم بحفظ النص واللون كبيانات في القصة
      await widget.firestoreService.addStory(
        userId: uid,
        userName: userData.name,
        userPic: userData.profilePic,
        imageUrl: null,
        videoUrl: null,
        storyText: text,
        storyBackgroundColor: backgroundColor.toARGB32().toString(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم نشر القصة النصية بنجاح! 🎉'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }
}

class _DiaryComposer extends StatelessWidget {
  final VoidCallback onTap;

  const _DiaryComposer({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
      child: Row(
        children: [
          IconButton.filledTonal(
            onPressed: onTap,
            tooltip: 'إضافة صورة أو فيديو',
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 19),
            style: IconButton.styleFrom(
              foregroundColor: DesignTokens.primaryGold,
              backgroundColor: DesignTokens.primaryGold.withValues(alpha: 0.12),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Material(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(24),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Text(
                    'شارك شيئاً مع المجتمع...',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            onPressed: onTap,
            tooltip: 'إنشاء منشور',
            icon: const Icon(Icons.send_rounded, size: 18),
            style: IconButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: DesignTokens.primaryGold,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelsSection extends StatelessWidget {
  final FirestoreService firestoreService;
  final List<String> authorIds;
  final VoidCallback onCreateReel;
  final void Function(int initialIndex) onOpenReelsAt;

  const _ReelsSection({
    required this.firestoreService,
    required this.authorIds,
    required this.onCreateReel,
    required this.onOpenReelsAt,
  });

  @override
  Widget build(BuildContext context) {
    final safeAuthorIds = authorIds
        .where((uid) =>
            !BlockedUsersService.instance.blockedUids.contains(uid))
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                TextButton(
                  onPressed: () => onOpenReelsAt(0),
                  style: TextButton.styleFrom(foregroundColor: DesignTokens.primaryGold, padding: EdgeInsets.zero),
                  child: const Text('عرض الكل', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                const Spacer(),
                const Text('ريلز', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(width: 8),
                const Icon(Icons.video_collection_rounded, color: DesignTokens.primaryGold, size: 22),
              ],
            ),
          ),
          SizedBox(
            height: 220,
            child: StableStreamBuilder<List<ReelModel>>(
              stream: ContentVisibilityService.instance.filterStream(
                BlockedUsersService.instance
                  .filterReels(firestoreService.streamReelsFromAuthors(safeAuthorIds
                      .where((uid) =>
                          !BlockedUsersService.instance.blockedUids.contains(uid))
                      .toList())),
                authorIdOf: (r) => r.authorId,
              ),
              builder: (context, snapshot) {
                final reels = snapshot.data ?? const <ReelModel>[];
                // تجميع ريلزات كل ناشر في بطاقة واحدة — الأحدث أولاً
                final groups = <String, List<ReelModel>>{};
                for (final reel in reels) {
                  groups.putIfAbsent(reel.authorId, () => []).add(reel);
                }
                final authorGroups = groups.values
                    .map((list) => (
                          latest: list.first,
                          count: list.length,
                          authorId: list.first.authorId,
                        ))
                    .toList();
                return ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: authorGroups.length.clamp(0, 10) + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) return _CreateReelCard(onTap: onCreateReel);
                    final group = authorGroups[index - 1];
                    return _AuthorReelsCard(
                      latestReel: group.latest,
                      reelCount: group.count,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReelsFeedPage(authorId: group.authorId),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

}

/// بطاقة ريلز مجمّعة حسب الناشر — تعرض أحدث ريلز + عدد ريلزات الناشر
class _AuthorReelsCard extends StatelessWidget {
  final ReelModel latestReel;
  final int reelCount;
  final VoidCallback onTap;

  const _AuthorReelsCard({
    required this.latestReel,
    required this.reelCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _ReelCardWidget(reel: latestReel, reelIndex: 0, onTap: onTap),
        if (reelCount > 1)
          Positioned(
            top: 6,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: DesignTokens.primaryGold.withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.video_library_rounded,
                        color: DesignTokens.primaryGold, size: 12),
                    const SizedBox(width: 3),
                    Text(
                      '$reelCount',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ReelCardWidget extends StatefulWidget {
  final ReelModel reel;
  final int reelIndex;
  final VoidCallback onTap;

  const _ReelCardWidget({
    required this.reel,
    required this.reelIndex,
    required this.onTap,
  });

  @override
  State<_ReelCardWidget> createState() => _ReelCardWidgetState();
}

class _ReelCardWidgetState extends State<_ReelCardWidget> {
  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  bool _videoFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.reel.thumbnailUrl == null || widget.reel.thumbnailUrl!.isEmpty) {
      _initializeVideo();
    }
  }

  Future<void> _initializeVideo() async {
    try {
      _videoController = VideoPlayerController.networkUrl(Uri.parse(widget.reel.videoUrl));
      await _videoController!.initialize();
      await _videoController!.seekTo(const Duration(milliseconds: 500));
      if (mounted) {
        setState(() {
          _isVideoInitialized = true;
        });
      }
    } catch (e) {
      debugPrint('Error initializing video: $e');
      if (mounted) setState(() => _videoFailed = true);
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: 115,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF242424),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.reel.thumbnailUrl != null && widget.reel.thumbnailUrl!.isNotEmpty)
              SmartCachedImage(
                imageUrl: widget.reel.thumbnailUrl!,
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF4A2C1A), Color(0xFF1A1A1A)],
                    ),
                  ),
                  child: const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(DesignTokens.primaryGold),
                      strokeWidth: 2,
                    ),
                  ),
                ),
                errorWidget: (context, url, error) => _buildVideoThumbnail(),
              )
            else
              _buildVideoThumbnail(),
            const Center(
              child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 38),
            ),
            // Gradient overlay bottom
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                    stops: [0.4, 1.0],
                  ),
                ),
              ),
            ),
            // Views badge top left
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 11),
                    const SizedBox(width: 2),
                    Text(
                      '${widget.reel.viewCount}',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            // User profile picture top right
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: ClipOval(
                  child: widget.reel.authorPic.isNotEmpty
                      ? SmartCachedImage(
                          imageUrl: widget.reel.authorPic,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(
                            color: Colors.grey,
                            child: const Icon(Icons.person, color: Colors.white54, size: 16),
                          ),
                          errorWidget: (context, url, error) => Container(
                            color: Colors.grey,
                            child: const Icon(Icons.person, color: Colors.white54, size: 16),
                          ),
                        )
                      : Container(
                          color: Colors.grey,
                          child: const Icon(Icons.person, color: Colors.white54, size: 16),
                        ),
                ),
              ),
            ),
            // Author name bottom
            Positioned(
              left: 8,
              right: 8,
              bottom: 10,
              child: Text(
                widget.reel.authorName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoThumbnail() {
    if (_isVideoInitialized && _videoController != null) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _videoController!.value.size.width,
          height: _videoController!.value.size.height,
          child: VideoPlayer(_videoController!),
        ),
      );
    }
    if (_videoFailed) {
      return Container(
        color: const Color(0xFF242424),
        child: const Center(
          child: Icon(Icons.videocam_off_outlined,
              color: Colors.white24, size: 34),
        ),
      );
    }
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4A2C1A), Color(0xFF1A1A1A)],
        ),
      ),
      child: const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(DesignTokens.primaryGold),
          strokeWidth: 2,
        ),
      ),
    );
  }
}

class _CreateReelCard extends StatelessWidget {
  final VoidCallback onTap;

  const _CreateReelCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 115,
        height: 220,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1B1B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: DesignTokens.primaryGold.withValues(alpha: 0.4), width: 1.5),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // User profile picture as background
            StableStreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection('users').doc(user?.uid).snapshots(),
              builder: (context, snapshot) {
                final userData = snapshot.data?.data() as Map<String, dynamic>?;
                final profilePic = userData?['profilePic'] as String?;
                return profilePic != null && profilePic.isNotEmpty
                    ? SmartCachedImage(
                        imageUrl: profilePic,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFF4A2C1A), Color(0xFF1A1A1A)],
                            ),
                          ),
                        ),
                        errorWidget: (context, url, error) => Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFF4A2C1A), Color(0xFF1A1A1A)],
                            ),
                          ),
                        ),
                      )
                    : Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF4A2C1A), Color(0xFF1A1A1A)],
                          ),
                        ),
                      );
              },
            ),
            // Dark overlay
            Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            // Center content
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: const BoxDecoration(
                      color: DesignTokens.primaryGold,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add_rounded, color: Colors.black, size: 32),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'إنشاء ريلز',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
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

class _StoriesSection extends StatefulWidget {
  final FirestoreService firestoreService;
  final List<String> authorIds;
  final VoidCallback onAddStory;

  const _StoriesSection({
    required this.firestoreService,
    required this.authorIds,
    required this.onAddStory,
  });

  @override
  State<_StoriesSection> createState() => _StoriesSectionState();
}

class _StoriesSectionState extends State<_StoriesSection> {
  // إطارات أصحاب القصص — تُجلب مرة واحدة لكل مجموعة مستخدمين
  Map<String, String?> _frames = {};
  String _framesKey = '';
  Future<Map<String, String?>>? _framesFuture;
  String _currentUserPic = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentUserPic();
  }

  Future<void> _loadCurrentUserPic() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return;
    try {
      final user = await widget.firestoreService.streamUserData(uid).first;
      if (mounted) setState(() => _currentUserPic = user.profilePic);
    } catch (_) {}
  }

  Future<Map<String, String?>> _loadFrames(List<String> uids) async {
    try {
      final profiles =
          await widget.firestoreService.getPublicUserProfiles(uids);
      return {
        for (final e in profiles.entries)
          e.key: (e.value.currentFrame?.isNotEmpty == true)
              ? e.value.currentFrame
              : null,
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Widget build(BuildContext context) {
    final firestoreService = widget.firestoreService;
    final safeAuthorIds = widget.authorIds
        .where((uid) =>
            !BlockedUsersService.instance.blockedUids.contains(uid))
        .toList();
    return Container(
      height: 110,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: StableStreamBuilder<List<StoryModel>>(
        stream: ContentVisibilityService.instance.filterStream(
          BlockedUsersService.instance
              .filterStories(firestoreService.streamStoriesFromAuthors(
                  safeAuthorIds
                      .where((uid) =>
                          !BlockedUsersService.instance.blockedUids.contains(uid))
                      .toList())),
          authorIdOf: (s) => s.userId,
        ),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              itemBuilder: (context, index) => RoyalShimmer(
                child: Container(
                  width: 80,
                  height: 100,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
            );
          }
          final stories = snapshot.data ?? [];
          final Map<String, List<StoryModel>> grouped = {};
          for (final s in stories) {
            grouped.putIfAbsent(s.userId, () => []).add(s);
          }
          final groups = grouped.entries.map((e) => e.value).toList();

          // جلب إطارات أصحاب القصص عند تغيّر مجموعة المستخدمين
          final authorIds = grouped.keys.toList()..sort();
          final framesKey = authorIds.join(',');
          if (_framesKey != framesKey) {
            _framesKey = framesKey;
            _framesFuture = _loadFrames(authorIds);
          }

          return FutureBuilder<Map<String, String?>>(
            future: _framesFuture,
            builder: (context, framesSnap) {
              if (framesSnap.hasData) _frames = framesSnap.data!;
              return _buildCardsList(context, stories, groups);
            },
          );
        },
      ),
    );
  }

  Widget _buildCardsList(BuildContext context, List<StoryModel> stories,
      List<List<StoryModel>> groups) {
    return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: groups.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return StoryCard(
                    group: const [],
                    isAddButton: true,
                    userPic: _currentUserPic,
                    onTap: widget.onAddStory);
              }
              final group = groups[index - 1];

              // الفهرس المسطح لأول قصة في المجموعة داخل القائمة الأصلية
              final flatStartIndex = stories.indexOf(group.first);

              return StoryCard(
                group: group,
                frameUrl: _frames[group.first.userId],
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StoryViewer(
                      stories: stories,
                      initialIndex: flatStartIndex,
                    ),
                  ),
                ),
              );
            },
          );
  }
}
