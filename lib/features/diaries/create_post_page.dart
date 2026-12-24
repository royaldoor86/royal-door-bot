import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:video_compress/video_compress.dart';
import '../../services/firestore_service.dart';
import '../../services/storage_service.dart';
import '../../services/ad_manager.dart';
import '../../models/post_model.dart';
import '../../models/privacy_model.dart';
import '../../app_theme.dart';
import '../../widgets/feature_lock_wrapper.dart';
import '../../widgets/web_banner_ad.dart';
import '../../widgets/social_autocomplete_field.dart';

class CreatePostPage extends StatefulWidget {
  final bool startWithVideoPicker;

  const CreatePostPage({super.key, this.startWithVideoPicker = false});

  @override
  State<CreatePostPage> createState() => _CreatePostPageState();
}

class _CreatePostPageState extends State<CreatePostPage> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _textFocusNode = FocusNode();
  final List<dynamic> _selectedImages = []; // File on mobile, XFile on web
  dynamic _selectedVideo; // File on mobile, XFile on web
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;
  // الرؤية تُدار على مستوى الشبكة (متابعون/أصدقاء) — لا يوجد مستوى خصوصية لكل منشور
  final PrivacyLevel _privacyLevel = PrivacyLevel.public;

  final FirestoreService _firestoreService = FirestoreService();
  String _authorName = '';

  @override
  void initState() {
    super.initState();
    _loadAuthorName();
    if (widget.startWithVideoPicker) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickVideo();
      });
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _textFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadAuthorName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final snap = await _firestoreService.streamUserData(user.uid).first;
      if (mounted) setState(() => _authorName = snap.name);
    } catch (_) {}
  }

  Future<void> _pickImages() async {
    final List<XFile> images = await _picker.pickMultiImage();
    if (images.isNotEmpty) {
      setState(() {
        _selectedVideo = null;
        if (kIsWeb) {
          _selectedImages.addAll(images); // XFile on web
        } else {
          _selectedImages.addAll(images.map((img) => File(img.path))); // File on mobile
        }
      });
    }
  }

  Future<void> _pickVideo() async {
    final XFile? video = await _picker.pickVideo(source: ImageSource.gallery);
    if (video != null) {
      setState(() {
        _selectedImages.clear();
        if (kIsWeb) {
          _selectedVideo = video; // XFile on web
        } else {
          _selectedVideo = File(video.path); // File on mobile
        }
      });
    }
  }

  Future<void> _handlePost() async {
    if (_textController.text.trim().isEmpty &&
        _selectedImages.isEmpty &&
        _selectedVideo == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('أضف نصًا أو صورة أو فيديو قبل النشر.')),
        );
      }
      return;
    }

    // عرض إعلان قبل النشر
    final adManager = AdManager();

    if (kIsWeb) {
      // على الويب، نعرض AdSense Banner بدلاً من Rewarded Ad
      await showWebBannerAdDialog(context);
    } else {
      adManager.showRewardedAd(
        onUserEarnedReward: (reward) {},
        onAdFailed: () {
          // إذا فشل الإعلان، نسمح بالنشر بدون إعلان
        },
      );

      // انتظار الإعلان لمدة 3 ثواني كحد أقصى
      await Future.delayed(const Duration(seconds: 3));
    }

    setState(() => _isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final userSnap = await _firestoreService.streamUserData(user.uid).first;

      List<String>? imageUrls;
      String? firstImageUrl;

      if (_selectedImages.isNotEmpty) {
        imageUrls = [];
        for (var img in _selectedImages) {
          final url = await StorageService.uploadDailyPostImage(img);
          imageUrls.add(url);
        }
        if (imageUrls.isNotEmpty) firstImageUrl = imageUrls.first;
      }

      String? videoUrl;
      String? videoThumbnailUrl;
      if (_selectedVideo != null) {
        videoUrl = await StorageService.uploadDailyPostVideo(_selectedVideo!);
        // توليد صورة مصغرة للفيديو لعرضها فوراً أثناء التحميل
        if (!kIsWeb) {
          try {
            final vPath = _selectedVideo is File
                ? (_selectedVideo as File).path
                : (_selectedVideo as XFile).path;
            final thumb =
                await VideoCompress.getFileThumbnail(vPath, quality: 50);
            if (await thumb.exists()) {
              videoThumbnailUrl = await StorageService.uploadDailyPostImage(
                  File(thumb.path));
            }
          } catch (_) {}
        }
      }

      final newPost = PostModel(
        id: '',
        authorId: user.uid,
        authorName: userSnap.name,
        authorPic: userSnap.profilePic,
        content: _textController.text.trim(),
        imageUrl: firstImageUrl ?? videoThumbnailUrl,
        imageUrls: imageUrls,
        videoUrl: videoUrl,
        createdAt: DateTime.now(),
        isVip: userSnap.accountLevel > 5,
        privacy: _privacyLevel,
      );

      await _firestoreService.addPost(newPost);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint("Post Error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FeatureLockWrapper(
      lockField: 'isMomentsLocked',
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
        backgroundColor: const Color(0xFF121212),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white70),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('إنشاء منشور',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18)),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: _isLoading
                  ? const Center(
                      child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                              color: AppTheme.royalGold, strokeWidth: 2)))
                  : ElevatedButton(
                      onPressed: _isLoading ? null : _handlePost,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.royalGold,
                          foregroundColor: Colors.black,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20))),
                      child: const Text('نشر',
                          style: TextStyle(fontWeight: FontWeight.bold))),
            ),
          ],
        ),
        body: Column(
          children: [
            // Header User Info
            _buildUserInfoHeader(),

            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    SocialAutocompleteField(
                        controller: _textController,
                        focusNode: _textFocusNode,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        decoration: const InputDecoration(
                            hintText: 'بماذا تفكر يا ملك؟ شاركنا لحظاتك...',
                            hintStyle:
                                TextStyle(color: Colors.white24, fontSize: 16),
                            border: InputBorder.none),
                        style:
                            const TextStyle(fontSize: 18, color: Colors.white)),

                    const SizedBox(height: 20),
                    if (_selectedVideo != null) _buildVideoPreview(),
                    if (_selectedImages.isNotEmpty) _buildImagesGrid(),
                    const SizedBox(height: 100), // Space for tools
                  ],
                ),
              ),
            ),

            // Fixed Tools at bottom, but flexible layout
            _buildBottomBar(),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildUserInfoHeader() {
    final user = FirebaseAuth.instance.currentUser;
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.white10,
            backgroundImage:
                user?.photoURL != null ? NetworkImage(user!.photoURL!) : null,
            child: user?.photoURL == null
                ? const Icon(Icons.person, color: Colors.white24)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_authorName.isNotEmpty
                    ? _authorName
                    : (user?.displayName ?? 'مستخدم ملكي'),
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                const Text('مرئي لأصدقائك ومتابعيك',
                    style: TextStyle(color: Colors.white38, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 10, top: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E1E1E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _toolItem(Icons.image_rounded, 'صور', Colors.green, _pickImages),
              _toolItem(
                  Icons.videocam_rounded, 'فيديو', Colors.blue, _pickVideo),
              _toolItem(Icons.tag_rounded, 'هاشتاج', Colors.purple, () {
                insertHashtagTrigger(_textController, _textFocusNode);
              }),
              _toolItem(Icons.alternate_email_rounded, 'منشن',
                  const Color(0xFFFF5C8A), () {
                insertMentionTrigger(_textController, _textFocusNode);
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _toolItem(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoPreview() {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
          color: Colors.black, borderRadius: BorderRadius.circular(15)),
      child: Stack(alignment: Alignment.center, children: [
        const Icon(Icons.play_circle_fill, color: AppTheme.royalGold, size: 50),
        Positioned(
            top: 10,
            right: 10,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => setState(() => _selectedVideo = null)),
            )),
        const Positioned(
            bottom: 15,
            child: Text("مقطع فيديو جاهز للنشر",
                style: TextStyle(color: Colors.white70, fontSize: 12))),
      ]),
    );
  }

  Widget _buildImagesGrid() {
    return GridView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.only(top: 10),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8),
      itemCount: _selectedImages.length,
      itemBuilder: (context, index) {
        final item = _selectedImages[index];
        return Stack(fit: StackFit.expand, children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: kIsWeb
                  ? Image.network((item as XFile).path, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Container(color: Colors.white10))
                  : Image.file(item as File, fit: BoxFit.cover)),
          Positioned(
              top: 5,
              right: 5,
              child: GestureDetector(
                  onTap: () => setState(() => _selectedImages.removeAt(index)),
                  child: const CircleAvatar(
                      radius: 12,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.close, color: Colors.white, size: 14))))
        ]);
      },
    );
  }
}
