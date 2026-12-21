import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/privacy_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/blocked_users_service.dart';
import '../../services/content_visibility_service.dart';
import '../profile/user_details_view_page.dart';
import 'reels_feed_page.dart';
import 'widgets/mention_text.dart';
import 'widgets/post_card.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

/// صفحة نتائج الهاشتاق — تعرض المنشورات والريلزات التي تحتوي على الوسم
class HashtagFeedPage extends StatefulWidget {
  final String tag;
  const HashtagFeedPage({super.key, required this.tag});

  @override
  State<HashtagFeedPage> createState() => _HashtagFeedPageState();
}

class _HashtagFeedPageState extends State<HashtagFeedPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final FirestoreService _firestore = FirestoreService();
  final String _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  late final Stream<List<PostModel>> _posts;
  late final Stream<List<ReelModel>> _reels;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _posts = _postsStream();
    _reels = _reelsStream();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Stream<List<PostModel>> _postsStream() {
    return ContentVisibilityService.instance.filterStream(
        BlockedUsersService.instance.filterPosts(
        FirebaseFirestore.instance
        .collection('posts')
        .where('hashtags', arrayContains: widget.tag)
        .where('privacy', isEqualTo: 'public')
        .snapshots()
        .map((snap) {
      final posts = snap.docs
          .map((doc) => PostModel.fromMap(doc.data(), doc.id))
          .toList();
      posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return posts;
    })),
        authorIdOf: (p) => p.authorId,
        isPublicContentOf: (p) => p.privacy == PrivacyLevel.public);
  }

  Stream<List<ReelModel>> _reelsStream() {
    return ContentVisibilityService.instance.filterStream(
        BlockedUsersService.instance.filterReels(
        FirebaseFirestore.instance
        .collection('reels')
        .where('hashtags', arrayContains: widget.tag)
        .where('privacy', isEqualTo: 'public')
        .snapshots()
        .map((snap) {
      final reels = snap.docs
          .map((doc) => ReelModel.fromMap(doc.data(), doc.id))
          .where((r) => r.privacy == PrivacyLevel.public)
          .toList();
      reels.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return reels;
    })),
        authorIdOf: (r) => r.authorId,
        isPublicContentOf: (r) => r.privacy == PrivacyLevel.public);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F1419),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F1419),
          foregroundColor: Colors.white,
          elevation: 0,
          title: MentionTagText(
            '#${widget.tag}',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold),
            tagColor: const Color(0xFF4FC3F7),
            onTagTap: (_) {},
          ),
          centerTitle: true,
        ),
        body: Column(
          children: [
            TabBar(
              controller: _tabController,
              labelColor: AppTheme.royalGold,
              unselectedLabelColor: Colors.white38,
              indicatorColor: AppTheme.royalGold,
              tabs: const [
                Tab(text: 'المنشورات'),
                Tab(text: 'الريلزات'),
                Tab(text: 'الأعضاء'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPostsTab(),
                  _buildReelsTab(),
                  _HashtagMembersTab(tag: widget.tag),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostsTab() {
    return StableStreamBuilder<List<PostModel>>(
      stream: _posts,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _errorState(snapshot.error);
        }
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: AppTheme.royalGold));
        }
        final posts = snapshot.data!;
        if (posts.isEmpty) {
          return _emptyState('لا توجد منشورات بهذا الهاشتاق بعد');
        }
        return RefreshIndicator(
          color: AppTheme.royalGold,
          onRefresh: () async {},
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: posts.length,
            itemBuilder: (context, i) => PostCard(
              post: posts[i],
              currentUid: _uid,
              onUpdate: (_) {},
            ),
          ),
        );
      },
    );
  }

  Widget _buildReelsTab() {
    return StableStreamBuilder<List<ReelModel>>(
      stream: _reels,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _errorState(snapshot.error);
        }
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: AppTheme.royalGold));
        }
        final reels = snapshot.data!;
        if (reels.isEmpty) {
          return _emptyState('لا توجد ريلزات بهذا الهاشتاق بعد');
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: reels.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) => _ReelResultCard(
            reel: reels[i],
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: Scaffold(
                      backgroundColor: Colors.black,
                      body: ReelsVerticalViewer(
                        reels: reels,
                        initialIndex: i,
                        firestore: _firestore,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _emptyState(String msg) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.tag_faces_rounded,
              color: Colors.white24, size: 64),
          const SizedBox(height: 12),
          Text(msg,
              style:
                  const TextStyle(color: Colors.white38, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _errorState(Object? error) {
    debugPrint('Hashtag feed error: $error');
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded,
              color: Colors.white24, size: 56),
          const SizedBox(height: 12),
          const Text('تعذر تحميل النتائج',
              style: TextStyle(color: Colors.white54, fontSize: 14)),
          const SizedBox(height: 4),
          Text('$error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white24, fontSize: 10)),
        ],
      ),
    );
  }
}

/// تبويب الأعضاء — يعرض المستخدمين الذين استخدموا الهاشتاق مع بحث بالاسم/الآيدي
class _HashtagMembersTab extends StatefulWidget {
  final String tag;
  const _HashtagMembersTab({required this.tag});

  @override
  State<_HashtagMembersTab> createState() => _HashtagMembersTabState();
}

class _HashtagMembersTabState extends State<_HashtagMembersTab> {
  final FirestoreService _firestore = FirestoreService();
  final TextEditingController _searchController = TextEditingController();
  List<UserModel> _members = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      // جمع معرّفات الكتّاب من المنشورات والريلزات التي تحمل الهاشتاق
      final postsSnap = await FirebaseFirestore.instance
          .collection('posts')
          .where('hashtags', arrayContains: widget.tag)
          .where('privacy', isEqualTo: 'public')
          .get();
      final reelsSnap = await FirebaseFirestore.instance
          .collection('reels')
          .where('hashtags', arrayContains: widget.tag)
          .where('privacy', isEqualTo: 'public')
          .get();

      final authorIds = <String>{};
      for (final d in postsSnap.docs) {
        final id = d.data()['authorId']?.toString();
        if (id != null && id.isNotEmpty) authorIds.add(id);
      }
      for (final d in reelsSnap.docs) {
        final id = d.data()['authorId']?.toString();
        if (id != null && id.isNotEmpty) authorIds.add(id);
      }

      // سقف أمان لعدد الملفات المطلوبة
      final ids = authorIds.take(100).toList();
      final profiles = await _firestore.getPublicUserProfiles(ids);
      if (!mounted) return;
      final list = profiles.values.toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      setState(() {
        _members = list;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Hashtag members load error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  List<UserModel> get _filtered {
    if (_query.isEmpty) return _members;
    final q = _query.trim().toLowerCase();
    return _members.where((u) {
      return u.name.toLowerCase().contains(q) ||
          u.royalId.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // شريط البحث عن الأفراد
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(21),
              border: Border.all(color: Colors.white12),
            ),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'ابحث عن فرد بالاسم أو الآيدي الملكي...',
                hintStyle: TextStyle(color: Colors.white30, fontSize: 12),
                prefixIcon:
                    Icon(Icons.search, color: Colors.white38, size: 20),
                border: InputBorder.none,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 4, vertical: 11),
              ),
            ),
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: AppTheme.royalGold));
    }
    final list = _filtered;
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _query.isEmpty
                  ? Icons.group_off_outlined
                  : Icons.person_search_outlined,
              color: Colors.white24,
              size: 56,
            ),
            const SizedBox(height: 12),
            Text(
              _query.isEmpty
                  ? 'لا يوجد أعضاء استخدموا هذا الهاشتاق بعد'
                  : 'لا توجد نتائج مطابقة للبحث',
              style: const TextStyle(color: Colors.white38, fontSize: 13),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      color: AppTheme.royalGold,
      onRefresh: () async => _loadMembers(),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (context, i) {
          final u = list[i];
          final hasPic = u.profilePic.isNotEmpty &&
              (Uri.tryParse(u.profilePic)?.host.isNotEmpty == true);
          return Material(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              leading: CircleAvatar(
                radius: 22,
                backgroundColor: Colors.black,
                backgroundImage:
                    hasPic ? CachedNetworkImageProvider(u.profilePic) : null,
                child: hasPic
                    ? null
                    : const Icon(Icons.person, color: Colors.white24),
              ),
              title: Text(u.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              subtitle: Text('@${u.royalId}',
                  style: const TextStyle(
                      color: AppTheme.royalGold, fontSize: 11)),
              trailing: const Icon(Icons.chevron_left,
                  color: Colors.white24, size: 20),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => UserDetailsViewPage(user: u)),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReelResultCard extends StatelessWidget {
  final ReelModel reel;
  final VoidCallback onTap;
  const _ReelResultCard({required this.reel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.horizontal(right: Radius.circular(16)),
              child: SizedBox(
                width: 110,
                height: 110,
                child: reel.thumbnailUrl != null &&
                        reel.thumbnailUrl!.isNotEmpty
                    ? SmartCachedImage(
                        imageUrl: reel.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            const Icon(Icons.videocam_off,
                                color: Colors.white24),
                      )
                    : Container(
                        color: Colors.black,
                        child: const Icon(Icons.play_circle_outline,
                            color: AppTheme.royalGold, size: 36),
                      ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reel.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    const SizedBox(height: 6),
                    MentionTagText(
                      reel.caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12, height: 1.4),
                    ),
                    const SizedBox(height: 6),
                    Text('${reel.viewCount} مشاهدة',
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
