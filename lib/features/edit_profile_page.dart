import 'dart:io';
import 'dart:async';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import '../services/firestore_service.dart';
import '../services/cloud_functions_service.dart';
import '../app_theme.dart';
import '../theme/design_tokens.dart';
import '../theme/reusable_widgets.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final FirestoreService _firestoreService = FirestoreService();
  final AudioPlayer _player = AudioPlayer();
  late final AudioRecorder _recorder;
  Timer? _recordingTimer;

  late TextEditingController _nameController;
  late TextEditingController _bioController;
  late TextEditingController _countryController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  bool _phoneVerified = false;
  DateTime? _birthDate;

  String _selectedGender = 'ذكر';
  String _selectedZodiac = 'الحمل';
  List<String> _userTags = [];
  dynamic _imageFile; // File on mobile, XFile on web
  Uint8List? _imageBytes; // Web preview bytes
  bool _isLoading = false;
  bool _isVoiceUploading = false;
  String? _voiceBioUrl;
  bool _isRecording = false;
  String? _currentProfilePicUrl;
  String? _currentProfileCoverUrl;
  dynamic _coverFile;
  Uint8List? _coverBytes; // Web preview bytes

  final List<String> _zodiacs = [
    'الحمل',
    'الثور',
    'الجوزاء',
    'السرطان',
    'الأسد',
    'العذراء',
    'الميزان',
    'العقرب',
    'القوس',
    'الجدي',
    'الدلو',
    'الحوت'
  ];

  final List<String> _availableInterests = [
    '#مسلم Mosque',
    '#ملكي 👑',
    '#رويال ⚜️',
    '#فخامة ✨',
    '#سيادة 🏛️',
    '#Ludo 🎮',
    '#PUBG 🔫',
    '#FIFA ⚽',
    '#ألعاب 🕹️',
    '#برمجة 💻',
    '#غناء 🎤',
    '#رسم 🎨',
    '#موسيقى 🎵',
    '#شعر 📜',
    '#أدب 📚',
    '#صيد 🦅',
    '#خيل 🐎',
    '#رماية 🏹',
    '#سباحة 🏊',
    '#لياقة 🏋️',
    '#سفر ✈️',
    '#مغامرة 🌋',
    '#طبيعة 🌿',
    '#تصوير 📸',
    '#استكشاف 🔭',
    '#قهوة ☕',
    '#طبخ 🍳',
    '#أزياء 👔',
    '#جمال 💄',
    '#صحة 🍏',
    '#بزنس 💼',
    '#حصاد ⭐',
    '#نجاح 🚀',
    '#طموح 🔝',
    '#إيجابية 🌟'
  ];

  @override
  void initState() {
    super.initState();
    _recorder = AudioRecorder();
    _nameController = TextEditingController();
    _bioController = TextEditingController();
    _countryController = TextEditingController();
    _phoneController = TextEditingController();
    _emailController = TextEditingController();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await _firestoreService.streamUserData(user.uid).first;
      setState(() {
        _nameController.text = doc.name;
        _bioController.text = doc.bio;
        _countryController.text = doc.country;
        _phoneController.text = doc.phoneNumber;
        _selectedGender = doc.gender;
        _selectedZodiac = doc.zodiac.isNotEmpty ? doc.zodiac : 'الحمل';
        _emailController.text = doc.email;
        _phoneVerified = doc.phoneVerified;
        _birthDate = doc.birthDate;
        _voiceBioUrl = doc.voiceBioUrl;
        _currentProfilePicUrl = doc.profilePic;
        _currentProfileCoverUrl = doc.profileCover;
        _userTags = List<String>.from(doc.tags);
      });
    }
  }

  void _toggleTag(String tag) {
    setState(() {
      if (_userTags.contains(tag)) {
        _userTags.remove(tag);
      } else {
        if (_userTags.length < 5) {
          _userTags.add(tag);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('يمكنك اختيار 5 اهتمامات فقط ⚠️')));
        }
      }
    });
  }

  Future<void> _pickAndUploadVoice() async {
    // on web, file.path is null — we must request bytes explicitly
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      withData: kIsWeb,
    );
    if (result == null) return;
    final picked = result.files.single;

    final ext =
        p.extension(picked.name).toLowerCase().replaceFirst('.', '');
    const allowed = ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus'];
    if (ext.isNotEmpty && !allowed.contains(ext)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'نوع الملف غير مدعوم. الرجاء اختيار ملف صوتي (mp3, wav, m4a, aac).'),
            backgroundColor: Colors.redAccent));
      }
      return;
    }

    try {
      Duration? duration;
      File? file;
      Uint8List? bytes;

      if (kIsWeb) {
        bytes = picked.bytes;
        if (bytes == null || bytes.isEmpty) return;
      } else {
        if (picked.path == null) return;
        file = File(picked.path!);
        duration = await _player.setFilePath(file.path);
        if (duration == null) return;

        if (duration.inSeconds > 61) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('يجب أن تكون مدة الصوت دقيقة كحد أقصى 🎤 ⚠️'),
                backgroundColor: Colors.redAccent));
          }
          return;
        }
      }

      setState(() => _isVoiceUploading = true);
      if (kIsWeb) {
        await _uploadVoiceBytes(bytes!, ext.isEmpty ? 'mp3' : ext,
            duration?.inSeconds ?? 0);
      } else {
        await _uploadVoiceFile(file!, duration!);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم رفع البصمة الصوتية بنجاح 🎤 ✅')));
      }
    } catch (e) {
      setState(() => _isVoiceUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('فشل رفع البصمة الصوتية: $e')));
      }
    }
  }

  Future<void> _uploadVoiceFile(File file, Duration duration) async {
    final bytes = await file.readAsBytes();
    final ext = p.extension(file.path).toLowerCase().replaceFirst('.', '');
    await _uploadVoiceBytes(bytes, ext.isEmpty ? 'm4a' : ext, duration.inSeconds);
  }

  Future<void> _uploadVoiceBytes(
      Uint8List bytes, String ext, int durationSeconds) async {
    setState(() => _isVoiceUploading = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isVoiceUploading = false);
      return;
    }

    final fingerprint = sha256.convert(bytes).toString();

    final String voiceFileName =
        'voice_${user.uid}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final ref =
        FirebaseStorage.instance.ref().child('voice_bios').child(voiceFileName);
    await ref.putData(bytes, SettableMetadata(contentType: 'audio/$ext'));
    final url = await ref.getDownloadURL();

    await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
      'voiceBioUrl': url,
      'voiceBioFingerprint': fingerprint,
      'voiceBioDurationSeconds': durationSeconds,
      'voiceBioFileSize': bytes.length,
    });

    setState(() {
      _voiceBioUrl = url;
      _isVoiceUploading = false;
    });
  }

  Future<void> _startRecording() async {
    try {
      if (kIsWeb) {
        // Recording not supported on web
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('التسجيل الصوتي غير مدعوم على الويب حالياً')));
        }
        return;
      }

      final hasPermission = await _recorder.hasPermission();
      if (hasPermission) {
        final dir = (await getTemporaryDirectory()).path;
        final user = FirebaseAuth.instance.currentUser;
        final filePath =
            '$dir/voice_${user?.uid ?? 'anon'}_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _recorder.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
          ),
          path: filePath,
        );
        setState(() => _isRecording = true);

        // إضافة مؤقت تلقائي لإيقاف التسجيل بعد دقيقة
        _recordingTimer?.cancel();
        _recordingTimer = Timer(const Duration(seconds: 60), () async {
          if (_isRecording) {
            await _stopRecordingAndUpload();
          }
        });
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('يرجى منح صلاحية الميكروفون أولاً')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل بدء التسجيل: $e')));
      }
    }
  }

  Future<void> _stopRecordingAndUpload() async {
    try {
      final path = await _recorder.stop();
      setState(() => _isRecording = false);
      if (path == null) return;
      final file = File(path);
      final duration = await _player.setFilePath(file.path);
      if (duration == null) return;
      await _uploadVoiceFile(file, duration);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم رفع البصمة الصوتية بنجاح 🎤 ✅')));
      }
    } catch (e) {
      setState(() => _isRecording = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل إنهاء التسجيل: $e')));
      }
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _isLoading = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        String? finalImageUrl = _currentProfilePicUrl;
        String? finalCoverUrl = _currentProfileCoverUrl;
        if (_imageFile != null) {
          final String fileName =
              '${user.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg';
          final ref = FirebaseStorage.instance
              .ref()
              .child('profile_pics')
              .child(fileName);

          if (kIsWeb && _imageFile is XFile) {
            // Web: Use XFile
            final bytes = await (_imageFile as XFile).readAsBytes();
            await ref.putData(
                bytes, SettableMetadata(contentType: 'image/jpeg'));
            finalImageUrl = await ref.getDownloadURL();
          } else {
            // Mobile: Use File
            await ref.putFile(_imageFile as File);
            finalImageUrl = await ref.getDownloadURL();
          }
        }
        if (_coverFile != null) {
          final String fileName =
              '${user.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg';
          final ref = FirebaseStorage.instance
              .ref()
              .child('profile_covers')
              .child(fileName);
          if (kIsWeb && _coverFile is XFile) {
            await ref.putData(
              await (_coverFile as XFile).readAsBytes(),
              SettableMetadata(contentType: 'image/jpeg'),
            );
          } else {
            await ref.putFile(_coverFile as File);
          }
          finalCoverUrl = await ref.getDownloadURL();
        }
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({
          'name': _nameController.text,
          'bio': _bioController.text,
          'country': _countryController.text,
          'gender': _selectedGender,
          'zodiac': _selectedZodiac,
          'phoneNumber': _phoneController.text,
          'email': _emailController.text.trim(),
          'birthDate': _birthDate != null
              ? Timestamp.fromDate(_birthDate!)
              : null,
          'profilePic': finalImageUrl,
          'profileCover': finalCoverUrl,
          'tags': _userTags,
        });
        FirestoreService.earnProfileCompleteXP();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تحديث الملف الشخصي بنجاح ✅')));
          Navigator.pop(context);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('خطأ: $e')));
        }
      }
    }
    setState(() => _isLoading = false);
  }

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 60);
    if (pickedFile == null) return;
    // image_cropper_for_web 6.x يتجمد على الويب عند الضغط على Crop —
    // نستخدم الصورة مباشرة (دائرة البروفايل تقصّها CircleAvatar أصلاً)
    final dynamic result =
        kIsWeb ? pickedFile : await _cropImage(pickedFile);
    if (result == null) return;
    final bytes = kIsWeb && result is XFile
        ? await result.readAsBytes()
        : null;
    if (mounted) {
      setState(() {
        _imageFile = result;
        _imageBytes = bytes;
      });
    }
  }

  Future<void> _pickCoverImage() async {
    final pickedFile = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 75);
    if (pickedFile == null) return;
    final coverFile = kIsWeb ? pickedFile : File(pickedFile.path);
    final bytes = kIsWeb ? await pickedFile.readAsBytes() : null;
    if (mounted) {
      setState(() {
        _coverFile = coverFile;
        _coverBytes = bytes;
      });
    }
  }

  Future<dynamic> _cropImage(XFile pickedFile) async {
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: pickedFile.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 90,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'قص الصورة الشخصية',
            toolbarColor: const Color(0xFF111827),
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: const Color(0xFFFFD400),
            lockAspectRatio: true,
            cropStyle: CropStyle.circle,
          ),
          IOSUiSettings(
            title: 'قص الصورة الشخصية',
            aspectRatioLockEnabled: true,
            cropStyle: CropStyle.circle,
          ),
          WebUiSettings(
            context: context,
          ),
        ],
      );
      if (cropped == null) return null;
      if (kIsWeb) {
        return XFile.fromData(await cropped.readAsBytes(),
            name: 'profile_${DateTime.now().millisecondsSinceEpoch}.jpg',
            mimeType: 'image/jpeg');
      }
      return File(cropped.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر قص الصورة: $e')),
        );
      }
      return null;
    }
  }

  void _showAllTagsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1E293B),
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          ),
          padding: const EdgeInsets.all(25),
          child: Column(
            children: [
              Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(5))),
              const SizedBox(height: 25),
              const Text('مكتبة الأوسمة والوسوم الملكية',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              const SizedBox(height: 20),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _availableInterests.map((tag) {
                        bool isSelected = _userTags.contains(tag);
                        return GestureDetector(
                          onTap: () {
                            _toggleTag(tag);
                            Navigator.pop(context);
                            _showAllTagsSheet();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? DesignTokens.primaryGold
                                  : Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: isSelected
                                      ? DesignTokens.primaryGold
                                      : Colors.white.withValues(alpha: 0.12)),
                            ),
                            child: Text(tag,
                                style: TextStyle(
                                    color: isSelected
                                        ? Colors.black
                                        : Colors.white,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal)),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              RoyalButton(
                  label: 'إغلاق', onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _countryController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _player.dispose();
    unawaited(_recorder.dispose());
    _recordingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          title: const Text('تعديل الملف الملكي',
              style:
                  TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          centerTitle: true,
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          actions: [
            _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(15),
                    child: RoyalLoadingIndicator(size: 20))
                : IconButton(
                    onPressed: _saveProfile,
                    icon: const Icon(Icons.check_circle,
                        color: DesignTokens.primaryGold, size: 28)),
          ],
        ),
        body: AppTheme.background(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Container(
                          width: 130,
                          height: 130,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: DesignTokens.primaryGold
                                    .withValues(alpha: 0.5),
                                width: 2),
                            boxShadow: [
                              BoxShadow(
                                  color: DesignTokens.primaryGold
                                      .withValues(alpha: 0.2),
                                  blurRadius: 20)
                            ],
                          ),
                          child: CircleAvatar(
                              radius: 65,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.05),
                              backgroundImage: _imageBytes != null
                                  ? MemoryImage(_imageBytes!)
                                  : (_imageFile != null && !kIsWeb
                                      ? FileImage(_imageFile! as File)
                                      : (_currentProfilePicUrl != null &&
                                              _currentProfilePicUrl!.isNotEmpty
                                          ? NetworkImage(_currentProfilePicUrl!)
                                          : null)) as ImageProvider?,
                              child: (_imageBytes == null &&
                                      _imageFile == null &&
                                      (_currentProfilePicUrl == null ||
                                          _currentProfilePicUrl!.isEmpty))
                                  ? const Icon(Icons.person,
                                      size: 65, color: Colors.white24)
                                  : null),
                        ),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                              color: DesignTokens.primaryGold,
                              shape: BoxShape.circle),
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: const Icon(Icons.camera_alt,
                                color: Colors.black, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildCoverPicker(),
                  const SizedBox(height: 30),
                  _buildSectionTitle('الاهتمامات والوسوم الملكية (اختر 5)'),
                  GestureDetector(
                    onTap: _showAllTagsSheet,
                    child: GlassCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 15, vertical: 15),
                      child: Row(
                        children: [
                          const Icon(Icons.stars_rounded,
                              color: DesignTokens.primaryGold, size: 25),
                          const SizedBox(width: 15),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                HeadingText(
                                    'افتح مكتبة الأوسمة والوسوم الملكية',
                                    fontSize: 13),
                                BodyText('انقر للاختيار من قائمة شاملة ومنظمة',
                                    fontSize: 11),
                              ],
                            ),
                          ),
                          Icon(Icons.arrow_forward_ios,
                              size: 16,
                              color: DesignTokens.primaryGold
                                  .withValues(alpha: 0.5)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _userTags
                        .map((tag) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                  color: DesignTokens.primaryGold
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                      color: DesignTokens.primaryGold
                                          .withValues(alpha: 0.3))),
                              child: Text(tag,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: DesignTokens.primaryGold)),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 30),
                  _buildSectionTitle('بصمة الصوت الملكية'),
                  GlassCard(
                    padding: const EdgeInsets.all(15),
                    child: Row(
                      children: [
                        Icon(Icons.mic,
                            color: _voiceBioUrl != null
                                ? Colors.greenAccent
                                : DesignTokens.primaryGold,
                            size: 30),
                        const SizedBox(width: 15),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              HeadingText(
                                  _voiceBioUrl != null
                                      ? 'لديك بصمة صوتية مسجلة ✅'
                                      : 'لم تضف بصمة صوتية بعد',
                                  fontSize: 13),
                              const BodyText('مدة الصوت المسموحة: دقيقة كاملة',
                                  fontSize: 11),
                            ],
                          ),
                        ),
                        _isVoiceUploading
                            ? const RoyalLoadingIndicator(size: 20)
                            : GestureDetector(
                                onTap: _pickAndUploadVoice,
                                onLongPressStart: (_) => _startRecording(),
                                onLongPressEnd: (_) =>
                                    _stopRecordingAndUpload(),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                  child: Text(
                                    _isRecording
                                        ? 'جاري التسجيل... حرر للإرسال'
                                        : (_voiceBioUrl != null
                                            ? 'تغيير'
                                            : 'رفع الآن'),
                                    style: const TextStyle(
                                        color: DesignTokens.primaryGold,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  _buildSectionTitle('المعلومات العامة'),
                  _buildTextField(
                      _nameController, 'الاسم المستعار', Icons.person_outline),
                  const SizedBox(height: 15),
                  _buildTextField(
                      _bioController, 'التوقيع (Bio)', Icons.edit_note,
                      maxLines: 2, maxLength: 80),
                  const SizedBox(height: 15),
                  _buildTextField(
                      _countryController, 'الدولة', Icons.location_on_outlined),
                  const SizedBox(height: 15),
                  _buildTextField(
                      _emailController, 'البريد الإلكتروني', Icons.email_outlined),
                  const SizedBox(height: 15),
                  _buildBirthDateField(),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                          child: _buildDropdownField(
                              'الجنس',
                              _selectedGender,
                              ['ذكر', 'أنثى', 'غير محدد'],
                              (v) => setState(() => _selectedGender = v!))),
                      const SizedBox(width: 15),
                      Expanded(
                          child: _buildDropdownField(
                              'البرج',
                              _selectedZodiac,
                              _zodiacs,
                              (v) => setState(() => _selectedZodiac = v!))),
                    ],
                  ),
                  const SizedBox(height: 30),
                  _buildSectionTitle('الاتصال والتوثيق الملكي'),
                  _buildPhoneField(),
                  const SizedBox(height: 50),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCoverPicker() {
    ImageProvider? coverImage;
    if (_coverBytes != null) {
      coverImage = MemoryImage(_coverBytes!);
    } else if (_coverFile != null && !kIsWeb) {
      coverImage = FileImage(_coverFile as File);
    } else if (_currentProfileCoverUrl != null &&
        _currentProfileCoverUrl!.isNotEmpty) {
      coverImage = NetworkImage(_currentProfileCoverUrl!);
    }

    return GestureDetector(
      onTap: _pickCoverImage,
      child: Container(
        height: 118,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: const Color(0xFF101B2B),
          image: coverImage == null
              ? null
              : DecorationImage(image: coverImage, fit: BoxFit.cover),
          border: Border.all(
              color: DesignTokens.primaryGold.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: DesignTokens.primaryGold.withValues(alpha: 0.12),
              blurRadius: 18,
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.58),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.62),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wallpaper_rounded,
                      color: DesignTokens.primaryGold, size: 30),
                  const SizedBox(height: 6),
                  Text(
                    coverImage == null
                        ? 'إضافة خلفية للبروفايل'
                        : 'تغيير خلفية البروفايل',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 3),
                  const Text('اختر صورة مستقلة من الاستوديو',
                      style: TextStyle(color: Colors.white60, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _normalizePhoneNumber(String value) {
    var phone = value.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (phone.startsWith('00')) {
      phone = '+${phone.substring(2)}';
    } else if (phone.startsWith('+')) {
      // الرقم يتضمن رمز الدولة مسبقاً — لا تعديل
    } else if (phone.startsWith('0')) {
      final digits = phone.substring(1);
      // الأرقام العراقية تبدأ بـ 07 ومتبوعة بـ 9 أرقام
      if (digits.length == 10 && digits.startsWith('7')) {
        phone = '+964$digits';
      } else {
        phone = '+$digits';
      }
    } else if (phone.startsWith('964')) {
      phone = '+$phone';
    } else {
      // رقم محلي بدون رمز دولة — لا نفترض العراق دائماً
      phone = '+$phone';
    }

    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) return null;
    return phone;
  }

  Widget _buildPhoneField() {
    final bool hasPhone = _phoneController.text.isNotEmpty;
    final bool isVerified = _phoneVerified;
    return Column(
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            children: [
              const Icon(Icons.phone_android,
                  color: DesignTokens.primaryGold, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CaptionText('رقم الهاتف الموثق', fontSize: 11),
                    Text(
                      hasPhone
                          ? _phoneController.text
                          : 'لم يتم ربط رقم هاتف بعد',
                      style: TextStyle(
                        color: hasPhone
                            ? DesignTokens.neutralWhite
                            : DesignTokens.neutralWhite.withValues(alpha: 0.24),
                        fontSize: 14,
                        fontWeight:
                            hasPhone ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              if (isVerified)
                const Icon(Icons.verified, color: Colors.greenAccent, size: 20),
              TextButton(
                onPressed: () async {
                  // استخدام Firebase Phone Auth مباشرة
                  final phoneController = TextEditingController();
                  final otpController = TextEditingController();
                  String? verificationId;

                  await showDialog(
                    context: context,
                    builder: (ctx) => StatefulBuilder(
                      builder: (context, setDialogState) {
                        return AlertDialog(
                          backgroundColor: const Color(0xFF1A1A1A),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                          title: const Text("تحقق من رقم الهاتف",
                              style: TextStyle(color: AppTheme.royalGold)),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (verificationId == null)
                                TextField(
                                  controller: phoneController,
                                  keyboardType: TextInputType.phone,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: const InputDecoration(
                                    hintText: "أدخل رقم الهاتف",
                                    hintStyle: TextStyle(color: Colors.white24),
                                  ),
                                )
                              else
                                Column(
                                  children: [
                                    const Text("أدخل رمز التحقق",
                                        style: TextStyle(color: Colors.white)),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: otpController,
                                      keyboardType: TextInputType.number,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 24,
                                          letterSpacing: 8),
                                      maxLength: 6,
                                      decoration: const InputDecoration(
                                          counterText: ""),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text("إلغاء",
                                  style: TextStyle(color: Colors.white38)),
                            ),
                            if (verificationId == null)
                              ElevatedButton(
                                onPressed: () async {
                                  final normalizedPhone =
                                      _normalizePhoneNumber(phoneController.text);
                                  if (normalizedPhone == null) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'أدخل رقم الهاتف بصيغة صحيحة، مثال: +9647800000000')),
                                    );
                                    return;
                                  }
                                  try {
                                    await FirebaseAuth.instance
                                        .verifyPhoneNumber(
                                      phoneNumber: normalizedPhone,
                                      verificationCompleted:
                                          (PhoneAuthCredential
                                              credential) async {
                                        Navigator.pop(ctx);
                                        final user =
                                            FirebaseAuth.instance.currentUser;
                                        if (user != null) {
                                          await user
                                              .linkWithCredential(credential);
                                          setState(() {
                                            _phoneController.text =
                                            normalizedPhone;
                                            _phoneVerified = true;
                                          });
                                          await FirebaseFirestore.instance
                                              .collection('users')
                                              .doc(user.uid)
                                              .update({
                                            'phoneNumber': normalizedPhone,
                                            'phoneVerified': true,
                                          });
                                          await CloudFunctionsService()
                                              .claimVerificationReward('phone');
                                          if (mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'تم ربط وتوثيق الهاتف بنجاح 📱✅')));
                                          }
                                        }
                                      },
                                      verificationFailed:
                                          (FirebaseAuthException e) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          SnackBar(
                                              content:
                                                  Text('فشل: ${e.message}')),
                                        );
                                      },
                                      codeSent: (String vid, int? resendToken) {
                                        setDialogState(() {
                                          verificationId = vid;
                                        });
                                      },
                                      codeAutoRetrievalTimeout: (String vid) {},
                                    );
                                  } catch (e) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text('خطأ: $e')),
                                    );
                                  }
                                },
                                child: const Text("إرسال"),
                              )
                            else
                              ElevatedButton(
                                onPressed: () async {
                                  try {
                                    PhoneAuthCredential credential =
                                        PhoneAuthProvider.credential(
                                      verificationId: verificationId!,
                                      smsCode: otpController.text.trim(),
                                    );
                                    await FirebaseAuth.instance.currentUser
                                        ?.linkWithCredential(credential);
                                    Navigator.pop(ctx);
                                    setState(() {
                                      _phoneController.text =
                                        _normalizePhoneNumber(
                                          phoneController.text) ??
                                        phoneController.text;
                                      _phoneVerified = true;
                                    });
                                    final user =
                                        FirebaseAuth.instance.currentUser;
                                    if (user != null) {
                                      await FirebaseFirestore.instance
                                          .collection('users')
                                          .doc(user.uid)
                                          .update({
                                        'phoneNumber':
                                          _normalizePhoneNumber(
                                            phoneController.text) ??
                                          phoneController.text,
                                        'phoneVerified': true,
                                      });
                                      await CloudFunctionsService()
                                          .claimVerificationReward('phone');
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(const SnackBar(
                                                content: Text(
                                                    'تم ربط وتوثيق الهاتف بنجاح 📱✅')));
                                      }
                                    }
                                  } catch (e) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text('خطأ: $e')),
                                    );
                                  }
                                },
                                child: const Text("تأكيد"),
                              ),
                          ],
                        );
                      },
                    ),
                  );
                },
                child: Text(
                  isVerified
                      ? 'تغيير'
                      : (hasPhone ? 'توثيق' : 'ربط الآن'),
                  style: const TextStyle(
                      color: DesignTokens.primaryGold,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        if (!isVerified)
          const Padding(
            padding: EdgeInsets.only(top: 8, right: 5),
            child: Text(
              '⚠️ ربط الهاتف يتيح لك الدخول لحسابك من أي جهاز بسهولة.',
              style: TextStyle(color: Colors.amberAccent, fontSize: 10),
            ),
          ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) => Padding(
      padding: const EdgeInsets.only(bottom: 10, right: 5),
      child: HeadingText(title,
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: DesignTokens.primaryGold));

  Widget _buildBirthDateField() {
    final dateText = _birthDate == null
        ? 'اختر تاريخ الميلاد'
        : '${_birthDate!.year}/${_birthDate!.month.toString().padLeft(2, '0')}/${_birthDate!.day.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CaptionText('تاريخ الميلاد', fontSize: 12),
        const SizedBox(height: 5),
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate:
                    _birthDate ?? DateTime(now.year - 20, now.month, now.day),
                firstDate: DateTime(1900),
                lastDate: now,
              );
              if (picked != null) {
                setState(() => _birthDate = picked);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.cake_outlined,
                      color: DesignTokens.primaryGold, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      dateText,
                      style: TextStyle(
                        color: _birthDate == null
                            ? DesignTokens.neutralWhite.withValues(alpha: 0.4)
                            : DesignTokens.neutralWhite,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const Icon(Icons.calendar_today_outlined,
                      color: DesignTokens.primaryGold, size: 18),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextField(
      TextEditingController ctrl, String label, IconData icon,
      {int maxLines = 1, int? maxLength, bool isNumber = false}) {
    return RoyalTextField(
      controller: ctrl,
      labelText: label,
      prefixIcon: icon,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: isNumber ? TextInputType.phone : TextInputType.text,
    );
  }

  Widget _buildDropdownField(String label, String value, List<String> items,
      ValueChanged<String?> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CaptionText(label, fontSize: 12),
        const SizedBox(height: 5),
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: value,
              dropdownColor: DesignTokens.backgroundDarkMedium,
              style: const TextStyle(
                  color: DesignTokens.neutralWhite, fontSize: 14),
              items: items
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
