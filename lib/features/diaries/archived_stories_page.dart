import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../models/reel_model.dart';
import '../../models/story_model.dart';
import '../../services/firestore_service.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_network_image.dart';
import 'reels_feed_page.dart';
import 'story_viewer.dart';

/// صفحة "المحفوظات" — تبويبان:
///  - القصص المحفوظة: القصص التي أضافها المستخدم إلى أرشيفه عبر زر الحفظ
///  - الريلزات المحفوظة: الريلز التي حفظها المستخدم عبر زر الحفظ في عارض الريلز
class ArchivedStoriesPage extends StatelessWidget {
  const ArchivedStoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final fs = FirestoreService();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0E0E),
        appBar: AppBar(
          backgroundColor: const Color(0xFF121212),
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'المحفوظات',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          bottom: const TabBar(
            labelColor: DesignTokens.primaryGold,
            unselectedLabelColor: Colors.white38,
            indicatorColor: DesignTokens.primaryGold,
            tabs: [
              Tab(text: 'القصص المحفوظة'),
              Tab(text: 'الريلزات المحفوظة'),
            ],
          ),
        ),
        body: uid.isEmpty
            ? const Center(
                child: Text('يجب تسجيل الدخول',
                    style: TextStyle(color: Colors.white54)))
            : TabBarView(
                children: [
                  _SavedStoriesTab(fs: fs, uid: uid),
                  _SavedReelsTab(fs: fs, uid: uid),
                ],
              ),
      ),
    );
  }
}

// ---------------- تبويب القصص المحفوظة ----------------

class _SavedStoriesTab extends StatelessWidget {
  final FirestoreService fs;
  final String uid;
  const _SavedStoriesTab({required this.fs, required this.uid});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<StoryModel>>(
      stream: fs.streamArchivedStories(uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(
                  color: DesignTokens.primaryGold));
        }
        if (snapshot.hasError) {
          return const Center(
            child: Text('تعذر تحميل القصص المحفوظة',
                style: TextStyle(color: Colors.white54)),
          );
        }
        final stories = snapshot.data ?? const <StoryModel>[];
        if (stories.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bookmark_border,
                    color: Colors.white24, size: 64),
                SizedBox(height: 12),
                Text('لا توجد قصص محفوظة بعد',
                    style: TextStyle(color: Colors.white54)),
                SizedBox(height: 4),
                Text('احفظ أي قصة من عارض القصص لتظهر هنا',
                    style:
                        TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
          );
        }
        return GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.72,
          ),
          itemCount: stories.length,
          itemBuilder: (context, index) {
            final story = stories[index];
            final hasVideo =
                story.videoUrl != null && story.videoUrl!.isNotEmpty;
            final isExpired = story.expiresAt != null &&
                story.expiresAt!.isBefore(DateTime.now());
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StoryViewer(
                    stories: stories,
                    initialIndex: index,
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasVideo)
                      Container(
                        color: Colors.black87,
                        child: const Icon(Icons.videocam,
                            color: Colors.white38, size: 32),
                      )
                    else if (story.imageUrl != null &&
                        story.imageUrl!.isNotEmpty)
                      SmartCachedImage(
                        imageUrl: story.imageUrl!,
                        fit: BoxFit.cover,
                      )
                    else
                      Container(
                        color: const Color(0xFF1E1E1E),
                        child: Center(
                          child: Text(
                            story.storyText ?? '',
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11),
                          ),
                        ),
                      ),
                    // شارة "منتهية" إذا تجاوزت الـ 24 ساعة
                    if (isExpired)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('منتهية',
                              style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 9)),
                        ),
                      ),
                    if (hasVideo)
                      const Positioned(
                        bottom: 6,
                        left: 6,
                        child: Icon(Icons.play_circle_fill,
                            color: Colors.white70, size: 22),
                      ),
                    // اسم صاحب القصة
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black54
                            ],
                          ),
                        ),
                        child: Text(
                          story.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold),
                        ),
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
}

// ---------------- تبويب الريلزات المحفوظة ----------------

class _SavedReelsTab extends StatelessWidget {
  final FirestoreService fs;
  final String uid;
  const _SavedReelsTab({required this.fs, required this.uid});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ReelModel>>(
      stream: fs.streamSavedReels(uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(
                  color: DesignTokens.primaryGold));
        }
        if (snapshot.hasError) {
          return const Center(
            child: Text('تعذر تحميل الريلزات المحفوظة',
                style: TextStyle(color: Colors.white54)),
          );
        }
        final reels = snapshot.data ?? const <ReelModel>[];
        if (reels.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.video_library_outlined,
                    color: Colors.white24, size: 64),
                SizedBox(height: 12),
                Text('لا توجد ريلزات محفوظة بعد',
                    style: TextStyle(color: Colors.white54)),
                SizedBox(height: 4),
                Text('احفظ أي ريلز من زر الحفظ ليظهر هنا',
                    style:
                        TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
          );
        }
        return GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.6,
          ),
          itemCount: reels.length,
          itemBuilder: (context, index) {
            final reel = reels[index];
            final thumb = (reel.thumbnailUrl ?? '').trim();
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ReelsFeedPage(
                    savedOnly: true,
                    reelId: reel.id,
                    initialIndex: index,
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumb.isNotEmpty)
                      SmartCachedImage(
                        imageUrl: thumb,
                        fit: BoxFit.cover,
                      )
                    else
                      Container(
                        color: Colors.black87,
                        child: const Icon(Icons.video_library_outlined,
                            color: Colors.white38, size: 32),
                      ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black54
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Positioned(
                      top: 6,
                      left: 6,
                      child: Icon(Icons.play_circle_fill,
                          color: Colors.white70, size: 24),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        child: Text(
                          reel.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold),
                        ),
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
}
