import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_compress/video_compress.dart';
import 'package:video_player/video_player.dart';

import '../../app_theme.dart';
import '../../models/privacy_model.dart';
import '../../models/reel_model.dart';
import '../../services/firestore_service.dart';
import '../../services/storage_service.dart';
import '../../widgets/privacy_selector.dart';
import '../../widgets/social_autocomplete_field.dart';

class CreateReelPage extends StatefulWidget {
  const CreateReelPage({super.key});

  @override
  State<CreateReelPage> createState() => _CreateReelPageState();
}

class _CreateReelPageState extends State<CreateReelPage> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();
  final FirestoreService _firestoreService = FirestoreService();

  XFile? _selectedVideo;
  VideoPlayerController? _previewController;
  bool _isPublishing = false;
  double _uploadProgress = 0;
  String? _errorMessage;
  PrivacyLevel _privacy = PrivacyLevel.public;
  bool _isMuted = false;

  @override
  void dispose() {
    _captionController.dispose();
    _previewController?.dispose();
    super.dispose();
  }

  Future<void> _pickVideo(ImageSource source) async {
    try {
      final video = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: 180),
      );
      if (video == null) return;

      await _previewController?.dispose();
      _previewController = null;

      VideoPlayerController controller;
      if (kIsWeb) {
        controller = VideoPlayerController.networkUrl(Uri.parse(video.path));
      } else {
        controller = VideoPlayerController.file(File(video.path));
      }

      await controller.initialize();
      controller.setLooping(true);
      controller.play();

      if (!mounted) return;
      setState(() {
        _selectedVideo = video;
        _previewController = controller;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر تحميل المعاينة: $e';
      });
    }
  }

  void _showSourcePicker() {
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
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'اختيار فيديو للريلز',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.camera_outlined, color: AppTheme.royalGold, size: 28),
              title: const Text('تصوير ريلز بالكامل', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _pickVideo(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.video_collection_outlined, color: Colors.blueAccent, size: 28),
              title: const Text('اختيار من المعرض', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _pickVideo(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _publish() async {
    if (_selectedVideo == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى اختيار أو تصوير فيديو أولاً'), backgroundColor: Colors.redAccent),
        );
      }
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يجب تسجيل الدخول أولاً'), backgroundColor: Colors.redAccent),
        );
      }
      return;
    }

    setState(() {
      _isPublishing = true;
      _uploadProgress = 0.05;
      _errorMessage = null;
    });

    try {
      // الحصول على بيانات المستخدم الآمنة بدون التعليق
      String authorName = 'مستخدم ملكي';
      String authorPic = '';
      bool isVip = false;

      try {
        final userDataMap = await _firestoreService.getUserData(user.uid);
        if (userDataMap != null) {
          authorName = userDataMap['name']?.toString() ?? user.displayName ?? 'مستخدم ملكي';
          authorPic = userDataMap['profilePic']?.toString() ?? user.photoURL ?? '';
          final level = (userDataMap['accountLevel'] as num?)?.toInt() ?? 0;
          isVip = level > 5;
        } else {
          authorName = user.displayName ?? 'مستخدم ملكي';
          authorPic = user.photoURL ?? '';
        }
      } catch (e) {
        debugPrint('تعذر جلب بيانات المستخدم كاملة، جاري الاستمرار بالحساب الأساسي: $e');
      }

      final uploaded = await StorageService.uploadReelVideo(
        _selectedVideo!,
        onProgress: (progress) {
          if (mounted) setState(() => _uploadProgress = progress);
        },
      );

      final reelUrl = uploaded['url']?.trim() ?? '';
      final reelPath = uploaded['path']?.trim() ?? '';
      if (reelUrl.isEmpty) throw Exception('لم يتم الحصول على رابط تشغيل الفيديو بعد الرفع');

      // إنشاء ورفع الصورة المصغرة من الفيديو
      String? thumbnailUrl;
      if (!kIsWeb) {
        try {
          final videoFile = File(_selectedVideo!.path);
          final thumbnailFile = await VideoCompress.getFileThumbnail(
            videoFile.path,
            quality: 75,
          );
          if (thumbnailFile != null && await thumbnailFile.exists()) {
            thumbnailUrl = await StorageService.uploadReelThumbnail(thumbnailFile);
          }
        } catch (e) {
          debugPrint('تعذر إنشاء الصورة المصغرة: $e');
        }
      }

      await _firestoreService.addReel(ReelModel(
        id: '',
        authorId: user.uid,
        authorName: authorName,
        authorPic: authorPic,
        videoUrl: reelUrl,
        thumbnailUrl: thumbnailUrl,
        storagePath: reelPath,
        caption: _captionController.text.trim(),
        createdAt: DateTime.now(),
        isVip: isVip,
        privacy: _privacy,
      ));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم نشر الريلز بنجاح! 🎉'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      final message = 'تعذر نشر الريلز: $e';
      setState(() => _errorMessage = message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isPublishing = false;
        });
      }
    }
  }

  void _addHashtag(String tag) {
    final text = _captionController.text;
    if (!text.contains(tag)) {
      _captionController.text = text.isEmpty ? tag : '$text $tag';
      _captionController.selection = TextSelection.fromPosition(
        TextPosition(offset: _captionController.text.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF101010),
        appBar: AppBar(
          backgroundColor: const Color(0xFF101010),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text(
            'إنشاء ريلز',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
          ),
          centerTitle: true,
          actions: [
            if (_isPublishing)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: AppTheme.royalGold, strokeWidth: 2.5),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: ElevatedButton(
                  onPressed: _publish,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.royalGold,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  ),
                  child: const Text('نشر', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Upload Progress Bar
              if (_isPublishing) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E1E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.royalGold.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('جاري نشر الريلز...', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                          Text('${(_uploadProgress * 100).toInt()}%', style: const TextStyle(color: AppTheme.royalGold, fontWeight: FontWeight.bold, fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: _uploadProgress,
                          backgroundColor: Colors.white10,
                          valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.royalGold),
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Video Selection & Preview Card
              Container(
                height: 380,
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1B1B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white10),
                ),
                child: _selectedVideo == null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                color: AppTheme.royalGold.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.video_library_rounded,
                                size: 42,
                                color: AppTheme.royalGold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'شارك فيديو ريلز مميز',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'اختر فيديو من المعرض أو قم بالتصوير مباشرة',
                              style: TextStyle(color: Colors.white54, fontSize: 12),
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              onPressed: _showSourcePicker,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('اختيار فيديو'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.royalGold,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_previewController != null && _previewController!.value.isInitialized)
                              FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _previewController!.value.size.width,
                                  height: _previewController!.value.size.height,
                                  child: VideoPlayer(_previewController!),
                                ),
                              )
                            else
                              const Center(child: CircularProgressIndicator(color: AppTheme.royalGold)),

                            // Overlay Play / Mute / Change Controls
                            GestureDetector(
                              onTap: () {
                                if (_previewController != null) {
                                  setState(() {
                                    _previewController!.value.isPlaying
                                        ? _previewController!.pause()
                                        : _previewController!.play();
                                  });
                                }
                              },
                              child: AnimatedOpacity(
                                opacity: (_previewController?.value.isPlaying ?? true) ? 0.0 : 1.0,
                                duration: const Duration(milliseconds: 200),
                                child: Container(
                                  color: Colors.black38,
                                  child: const Center(
                                    child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 64),
                                  ),
                                ),
                              ),
                            ),

                            // Top Action Buttons
                            Positioned(
                              top: 12,
                              left: 12,
                              right: 12,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  IconButton.filled(
                                    onPressed: () {
                                      if (_previewController != null) {
                                        setState(() {
                                          _isMuted = !_isMuted;
                                          _previewController!.setVolume(_isMuted ? 0 : 1);
                                        });
                                      }
                                    },
                                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                                    icon: Icon(
                                      _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  IconButton.filled(
                                    onPressed: () {
                                      setState(() {
                                        _selectedVideo = null;
                                        _previewController?.dispose();
                                        _previewController = null;
                                      });
                                    },
                                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                                  ),
                                ],
                              ),
                            ),

                            // Change Video Badge at bottom
                            Positioned(
                              bottom: 12,
                              right: 12,
                              child: GestureDetector(
                                onTap: _showSourcePicker,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 16),
                                      SizedBox(width: 4),
                                      Text('تغيير الفيديو', style: TextStyle(color: Colors.white, fontSize: 11)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),

              const SizedBox(height: 18),

              // Caption Input
              SocialAutocompleteField(
                controller: _captionController,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'اكتب وصفاً للريلز أو أضف هاشتاجات...',
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF1B1B1B),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppTheme.royalGold, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),

              // Hashtags Shortcut Chips
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildHashtagChip('#ريلز'),
                  _buildHashtagChip('#الملكي'),
                  _buildHashtagChip('#فيديو'),
                  _buildHashtagChip('#مرح'),
                  _buildHashtagChip('#تريند'),
                ],
              ),

              const SizedBox(height: 18),

              // Privacy Level Selector
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1B1B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.privacy_tip_outlined, color: AppTheme.royalGold),
                    const SizedBox(width: 12),
                    const Text('خصوصية المشاهدة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    SizedBox(
                      width: 140,
                      child: PrivacyDropdown(
                        selectedPrivacy: _privacy,
                        onPrivacyChanged: (value) => setState(() => _privacy = value),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHashtagChip(String tag) {
    return ActionChip(
      label: Text(tag, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      backgroundColor: const Color(0xFF252525),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onPressed: () => _addHashtag(tag),
    );
  }
}
