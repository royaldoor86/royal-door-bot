import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../models/story_model.dart';
import '../../../services/privacy_service.dart';
import '../../../widgets/royal_frame_widget.dart';
import '../../../app_theme.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class StoryCard extends StatelessWidget {
  final List<StoryModel> group;
  final VoidCallback onTap;
  final bool isAddButton;
  final String? frameUrl;
  final String? userPic;

  const StoryCard({
    super.key,
    required this.group,
    required this.onTap,
    this.isAddButton = false,
    this.frameUrl,
    this.userPic,
  });

  Future<bool> _canViewStories() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return false;

    for (var story in group) {
      // Owner can always view their own stories
      if (story.userId == currentUser.uid) continue;

      final canView = await PrivacyService.canViewContent(
        contentOwnerId: story.userId,
        privacyLevel: story.privacy,
        viewerId: currentUser.uid,
      );

      if (!canView) return false;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    
    if (isAddButton) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 75,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24, width: 1.5),
                    ),
                    child: ClipOval(
                      child: (userPic != null &&
                              userPic!.isNotEmpty &&
                              Uri.tryParse(userPic!)?.host.isNotEmpty == true)
                          ? SmartCachedImage(
                              imageUrl: userPic!,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                  color: Colors.white10,
                                  child: const Icon(Icons.person,
                                      color: Colors.white24, size: 35)),
                              errorWidget: (context, url, error) =>
                                  const Icon(Icons.person,
                                      color: Colors.white24, size: 35),
                            )
                          : const Icon(Icons.person,
                              color: Colors.white24, size: 35),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: AppTheme.royalGold, shape: BoxShape.circle),
                        child: const Icon(Icons.add, color: Colors.black, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'قصتي',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      );
    }

    final first = group.first;
    // التحقق مما إذا كانت جميع القصص في المجموعة قد شوهدت
    final bool allViewed = group.every((s) => s.viewers.contains(currentUid));

    return GestureDetector(
      onTap: () async {
        final canView = await _canViewStories();
        if (canView) {
          onTap();
        } else {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('ليس لديك صلاحية لعرض هذه القصص')),
            );
          }
        }
      },
      child: Container(
        width: 80,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: allViewed
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFF833AB4), Color(0xFFE1306C), Color(0xFFF77737)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                border: allViewed ? Border.all(color: Colors.white24, width: 1.5) : null,
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black,
                  border: Border.all(color: Colors.black, width: 2),
                ),
                child: Builder(builder: (context) {
                  final Widget avatar = (first.userPic.isNotEmpty && Uri.tryParse(first.userPic)?.host.isNotEmpty == true)
                    ? SmartCachedImage(
                        imageUrl: first.userPic,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Container(color: Colors.white10),
                        errorWidget: (context, url, error) => const Icon(Icons.person, color: Colors.white24),
                      )
                    : (first.imageUrl != null && first.imageUrl!.isNotEmpty && Uri.tryParse(first.imageUrl!)?.host.isNotEmpty == true)
                      ? SmartCachedImage(
                          imageUrl: first.imageUrl!,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(color: Colors.white10),
                          errorWidget: (context, url, error) => const Icon(Icons.person, color: Colors.white24),
                        )
                      : const Icon(Icons.person, color: Colors.white24);
                  if (frameUrl != null && frameUrl!.isNotEmpty) {
                    return RoyalFrameWidget(
                      frameUrl: frameUrl,
                      size: 80,
                      child: avatar,
                    );
                  }
                  return ClipOval(child: avatar);
                }),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              first.userName,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: allViewed ? Colors.white38 : Colors.white,
                fontSize: 11,
                fontWeight: allViewed ? FontWeight.normal : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
