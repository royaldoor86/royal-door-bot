import 'dart:ui';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:geolocator/geolocator.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart' as emoji;
import '../../services/firestore_service.dart';
import '../../services/user_settings_service.dart';
import '../../services/storage_service.dart';
import '../../services/blocked_users_service.dart';
import '../../models/chat_model.dart';
import '../../models/user_model.dart';
import '../../app_theme.dart';
import 'chat_message_widgets.dart';
import '../../widgets/feature_lock_wrapper.dart';
import 'widgets/voice_recording_widget.dart';
import 'services/recording_service.dart';
import 'widgets/media_viewers.dart';
import '../profile/user_profile_page.dart';
import '../rooms/widgets/gift_animation_widget.dart';
import '../../widgets/social_autocomplete_field.dart';
import 'widgets/chat_studio_sheet.dart';
import 'widgets/group_gift_sheet.dart';
import '../diaries/single_post_page.dart';
import '../diaries/reels_feed_page.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class GroupChatPage extends StatefulWidget {
  final ChatRoomModel room;

  const GroupChatPage({super.key, required this.room});

  @override
  State<GroupChatPage> createState() => _GroupChatPageState();
}

class _GroupChatPageState extends State<GroupChatPage>
    with TickerProviderStateMixin {
  final TextEditingController _messageController = TextEditingController();
  final FirestoreService _firestoreService = FirestoreService();
  final ScrollController _scrollController = ScrollController();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final ImagePicker _picker = ImagePicker();
  final RecordingService _recordingService = RecordingService();
  bool _showEmojiPicker = false;

  StreamSubscription<List<MessageModel>>? _messageSubscription;
  StreamSubscription<DocumentSnapshot>? _roomSubscription;
  int _messageLimit = 30;
  MessageModel? _replyingTo;
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';

  String _searchQuery = "";
  bool _isSearching = false;
  late ChatRoomModel _currentRoom;

  // كاش ملفات المرسلين العامة (القراءة المباشرة مقيّدة بالمالك/الأدمن)
  final Map<String, UserModel> _senderProfileCache = {};
  final Set<String> _senderProfileLoading = {};
  String? _playingAudioUrl;
  Duration _audioPosition = Duration.zero;
  VideoPlayerController? _pipController;

  // التعديل والتثبيت والرسائل النظامية والكتابة
  MessageModel? _editingMessage;
  MessageModel? _topPinnedMessage;
  String _lastPinnedKey = '';
  Timer? _typingTimer;
  String _myDisplayName = '';

  // طابور هدايا المجموعة (استقبال)
  final Set<String> _seenMessageIds = <String>{};
  final List<MessageModel> _incomingGiftQueue = <MessageModel>[];
  bool _isGiftAnimationVisible = false;
  bool _giftMessagesPrimed = false;

  @override
  void initState() {
    super.initState();
    _currentRoom = widget.room;
    _setupMessageSubscription();
    _setupRoomSubscription();

    _firestoreService.getUserData(_currentUserId).then((data) {
      final name = data?['name']?.toString() ?? '';
      if (name.isNotEmpty && mounted) {
        setState(() => _myDisplayName = name);
      }
    });
    _scrollController.addListener(() {
      if (_scrollController.position.pixels ==
          _scrollController.position.maxScrollExtent) {
        setState(() => _messageLimit += 30);
        _setupMessageSubscription();
      }
    });

    _audioPlayer.onPlayerComplete.listen((event) {
      if (mounted) {
        setState(() {
          _playingAudioUrl = null;
          _audioPosition = Duration.zero;
        });
      }
    });
    _audioPlayer.onPositionChanged.listen((p) {
      if (mounted && _playingAudioUrl != null) {
        setState(() => _audioPosition = p);
      }
    });
  }

  void _setupRoomSubscription() {
    _roomSubscription?.cancel();
    _roomSubscription = FirebaseFirestore.instance
        .collection('chatRooms')
        .doc(widget.room.id)
        .snapshots()
        .listen((snap) {
      if (snap.exists && mounted) {
        setState(() {
          _currentRoom = ChatRoomModel.fromMap(
              snap.data() as Map<String, dynamic>, snap.id);
        });
        _syncPinnedMessage();
        _ensureTypingProfiles();
      }
    });
  }

  void _syncPinnedMessage() {
    final pinned = _currentRoom.pinnedMessages;
    final key = pinned.join(',');
    if (key == _lastPinnedKey) return;
    _lastPinnedKey = key;
    if (pinned.isEmpty) {
      if (_topPinnedMessage != null) {
        setState(() => _topPinnedMessage = null);
      }
      return;
    }
    _fetchTopPinnedMessage(pinned.last);
  }

  Future<void> _fetchTopPinnedMessage(String messageId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('chatRooms')
          .doc(_currentRoom.id)
          .collection('messages')
          .doc(messageId)
          .get();
      if (doc.exists && mounted) {
        setState(() {
          _topPinnedMessage = MessageModel.fromMap(doc.data()!, doc.id);
        });
      }
    } catch (e) {
      debugPrint('Error fetching pinned message: $e');
    }
  }

  /// يضمن تحميل ملفات الأعضاء الذين يكتبون حالياً لعرض أسمائهم
  void _ensureTypingProfiles() {
    final typingIds = _currentRoom.typingStatus.entries
        .where((e) => e.value && e.key != _currentUserId)
        .map((e) => e.key)
        .toList();
    if (typingIds.isEmpty) return;
    _ensureUserProfiles(typingIds);
  }

  void _setupMessageSubscription() {
    _messageSubscription?.cancel();
    _messageSubscription = _firestoreService
        .streamMessages(_currentRoom.id, limit: _messageLimit, userId: _currentUserId)
        .listen((messages) {
      _processIncomingGiftMessages(messages);
      if (messages.isNotEmpty) {
        final currentUid = FirebaseAuth.instance.currentUser?.uid;
        if (currentUid != null) {
          final unreadIds = messages
              .where((m) => !m.isRead && m.senderId != currentUid)
              .map((m) => m.id)
              .toList();
          if (unreadIds.isNotEmpty) {
            _firestoreService.markMessagesAsRead(_currentRoom.id, unreadIds,
                readerId: currentUid);
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _messageSubscription?.cancel();
    _roomSubscription?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    _audioPlayer.dispose();
    _sfxPlayer.dispose();
    _pipController?.dispose();
    _recordingService.dispose();
    _typingTimer?.cancel();
    super.dispose();
  }

  Future<void> _sendVoiceMessage(String audioUrl, int duration) async {
    try {
      debugPrint(
          '[GroupChatPage] Sending voice message: $audioUrl, duration: $duration');

      final message = MessageModel(
        id: '',
        senderId: _currentUserId,
        text: 'رسالة صوتية 🎤',
        audioUrl: audioUrl,
        audioDuration: duration,
        timestamp: DateTime.now(),
        type: MessageType.audio,
      );

      await _firestoreService.sendMessage(_currentRoom.id, message);

      debugPrint('[GroupChatPage] Voice message sent successfully');

      try {
        if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
      } catch (e) {
        debugPrint('Error playing sound: $e');
      }
    } catch (e) {
      debugPrint('[GroupChatPage] Error sending voice message: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ في إرسال الرسالة الصوتية: $e'),
            backgroundColor: Colors.red[700],
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _playVoice(String url) async {
    if (_playingAudioUrl == url) {
      await _audioPlayer.stop();
      setState(() {
        _playingAudioUrl = null;
        _audioPosition = Duration.zero;
      });
    } else {
      await _audioPlayer.stop();
      setState(() {
        _playingAudioUrl = url;
        _audioPosition = Duration.zero;
      });
      await _audioPlayer.play(UrlSource(url));
    }
  }

  Future<void> _uploadAndSendImage() async {
    final XFile? image =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (image == null) return;
    File file = File(image.path);
    Reference storageRef = FirebaseStorage.instance.ref().child(
        'chat_media/${_currentRoom.id}/${DateTime.now().millisecondsSinceEpoch}.jpg');
    UploadTask uploadTask = storageRef.putFile(file);
    TaskSnapshot snapshot = await uploadTask;
    String downloadUrl = await snapshot.ref.getDownloadURL();

    final message = MessageModel(
      id: '',
      senderId: _currentUserId,
      text: 'صورة 🖼️',
      imageUrl: downloadUrl,
      timestamp: DateTime.now(),
      type: MessageType.image,
    );
    await _firestoreService.chargeChatMediaPoints(_currentUserId, 10);
    try {
      await _firestoreService.sendMessage(_currentRoom.id, message);
    } catch (e) {
      await _firestoreService.refundChatMediaPoints(_currentUserId, 10);
      rethrow;
    }
    if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
  }

  Future<void> _pickAndSendVideo() async {
    final video = await _picker.pickVideo(
        source: ImageSource.gallery, maxDuration: const Duration(minutes: 5));
    if (video == null) return;

    final storageRef = FirebaseStorage.instance.ref().child(
        'chat_media/${_currentRoom.id}/video_${DateTime.now().millisecondsSinceEpoch}.mp4');
    final snapshot = await storageRef.putFile(File(video.path));
    final downloadUrl = await snapshot.ref.getDownloadURL();
    final message = MessageModel(
      id: '',
      senderId: _currentUserId,
      text: 'فيديو 🎥',
      videoUrl: downloadUrl,
      timestamp: DateTime.now(),
      type: MessageType.video,
    );

    await _firestoreService.chargeChatMediaPoints(_currentUserId, 20);
    try {
      await _firestoreService.sendMessage(_currentRoom.id, message);
    } catch (e) {
      await _firestoreService.refundChatMediaPoints(_currentUserId, 20);
      rethrow;
    }
    if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
  }

  Future<void> _pickAndSendFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    if (picked.size > 25 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('حجم الملف كبير — الحد الأقصى 25MB')));
      }
      return;
    }
    if (!mounted) return;

    try {
      final safeName = picked.name.replaceAll(RegExp(r'[^\w.\-]'), '_');
      final fileName =
          'file_${DateTime.now().millisecondsSinceEpoch}_$safeName';
      final ref = FirebaseStorage.instance
          .ref()
          .child('chat_media/${_currentRoom.id}/$fileName');

      if (kIsWeb && picked.bytes != null) {
        await ref.putData(picked.bytes!,
            SettableMetadata(
                contentType: guessUploadMimeType(picked.name)));
      } else if (picked.path != null) {
        await ref.putFile(File(picked.path!));
      } else {
        throw StateError('لا يمكن قراءة الملف');
      }
      final downloadUrl = await ref.getDownloadURL();

      final message = MessageModel(
        id: '',
        senderId: _currentUserId,
        text: picked.name,
        fileUrl: downloadUrl,
        timestamp: DateTime.now(),
        type: MessageType.file,
        replyToId: _replyingTo?.id,
        replyToText: _replyingTo?.text,
      );
      await _firestoreService.sendMessage(_currentRoom.id, message);
      if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
      setState(() => _replyingTo = null);
    } catch (e) {
      debugPrint('Error sending file: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل إرسال الملف: $e')));
      }
    }
  }

  Future<void> _sendLocationMessage() async {
    try {
      LocationPermission permission =
          await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('إذن الموقع مطلوب لإرسال الموقع')));
        }
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('جاري تحديد الموقع... 📍'),
          duration: Duration(seconds: 2)));

      final position = await Geolocator.getCurrentPosition(
          locationSettings:
              const LocationSettings(accuracy: LocationAccuracy.high));

      final message = MessageModel(
        id: '',
        senderId: _currentUserId,
        text: 'موقعي الحالي 📍',
        timestamp: DateTime.now(),
        type: MessageType.location,
        location: {
          'latitude': position.latitude,
          'longitude': position.longitude,
        },
        replyToId: _replyingTo?.id,
        replyToText: _replyingTo?.text,
      );
      await _firestoreService.sendMessage(_currentRoom.id, message);
      if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
      setState(() => _replyingTo = null);
    } catch (e) {
      debugPrint('Error sending location: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر تحديد الموقع: $e')));
      }
    }
  }

  void _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    // وضع التعديل: تحديث الرسالة بدل إرسال جديدة
    if (_editingMessage != null) {
      final editing = _editingMessage!;
      await _firestoreService.updateMessageText(
          _currentRoom.id, editing.id, text);
      _messageController.clear();
      setState(() => _editingMessage = null);
      if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
      return;
    }

    final message = MessageModel(
      id: '',
      senderId: _currentUserId,
      text: text,
      timestamp: DateTime.now(),
      type: MessageType.text,
      replyToId: _replyingTo?.id,
      replyToText: _replyingTo?.text,
    );
    await _firestoreService.sendMessage(_currentRoom.id, message);
    if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
    _messageController.clear();
    _typingTimer?.cancel();
    _firestoreService.setTypingStatus(_currentRoom.id, _currentUserId, false);
    setState(() => _replyingTo = null);
    _scrollController.animateTo(0,
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _onTextChanged(String val) {
    _firestoreService.setTypingStatus(
        _currentRoom.id, _currentUserId, val.trim().isNotEmpty);
    _typingTimer?.cancel();
    if (val.trim().isNotEmpty) {
      _typingTimer = Timer(
          const Duration(milliseconds: 1500),
          () => _firestoreService.setTypingStatus(
              _currentRoom.id, _currentUserId, false));
    }
    setState(() {});
  }

  // --- هدايا المجموعة ---

  void _processIncomingGiftMessages(List<MessageModel> messages) {
    if (!_giftMessagesPrimed) {
      // أول تحميل: عرض الهدايا غير المقروءة فقط
      for (final m in messages.reversed) {
        _seenMessageIds.add(m.id);
        if (m.type == MessageType.gift &&
            m.senderId != _currentUserId &&
            !m.isRead) {
          _incomingGiftQueue.add(m);
        }
      }
      _giftMessagesPrimed = true;
      _showNextGiftAnimation();
      return;
    }
    for (final m in messages.reversed) {
      if (m.id.isEmpty || _seenMessageIds.contains(m.id)) continue;
      _seenMessageIds.add(m.id);
      if (m.type == MessageType.gift && m.senderId != _currentUserId) {
        _incomingGiftQueue.add(m);
      }
    }
    _showNextGiftAnimation();
  }

  void _showNextGiftAnimation() {
    if (_incomingGiftQueue.isEmpty ||
        _isGiftAnimationVisible ||
        !mounted) {
      return;
    }
    final message = _incomingGiftQueue.removeAt(0);
    _showGiftAnimationForMessage(message);
  }

  Future<void> _showGiftAnimationForMessage(MessageModel message,
      {bool isSender = false}) async {
    if (_isGiftAnimationVisible || !mounted) return;
    _isGiftAnimationVisible = true;
    try {
      Map<String, dynamic>? giftData;
      final giftId = message.giftId;
      if (giftId != null && giftId.isNotEmpty) {
        try {
          final doc = await FirebaseFirestore.instance
              .collection('gifts')
              .doc(giftId)
              .get();
          if (doc.exists) giftData = doc.data();
        } catch (_) {}
      }
      if (!mounted) return;

      final giftType = message.giftType ??
          giftData?['giftType']?.toString() ??
          giftData?['type']?.toString();
      final imageUrl = message.giftImage ??
          giftData?['imageUrl']?.toString() ??
          '';
      final storedVideo = giftData?['videoUrl']?.toString() ?? '';
      final giftVideoUrl = storedVideo.isNotEmpty
          ? storedVideo
          : (giftType == 'video' ? imageUrl : null);
      final myName =
          _myDisplayName.isNotEmpty ? _myDisplayName : 'أنت';
      final groupName = _currentRoom.groupName ?? 'المجموعة';
      final senderName = isSender
          ? myName
          : (_senderProfileCache[message.senderId]?.name ?? 'عضو');
      final receiverName = isSender
          ? (message.giftReceiverName ?? groupName)
          : (message.giftReceiverName ?? groupName);

      final resolvedImage = imageUrl.isNotEmpty
          ? await StorageService.resolveMediaUrl(imageUrl)
          : '';
      final resolvedVideo = giftVideoUrl != null && giftVideoUrl.isNotEmpty
          ? await StorageService.resolveMediaUrl(giftVideoUrl)
          : null;
      if (!mounted) return;

      await showDialog(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black.withValues(alpha: 0.5),
        builder: (ctx) => RoyalGiftAnimation(
          giftName: message.giftName ??
              giftData?['name']?.toString() ??
              'هدية',
          giftImageUrl: resolvedImage,
          giftVideoUrl: resolvedVideo,
          senderName: senderName,
          receiverName: receiverName,
          count: 1,
          giftType: giftType,
          soundUrl: giftData?['soundUrl']?.toString(),
          effectId: giftData?['effectId']?.toString() ?? giftId,
          effectVersion: int.tryParse(
              '${giftData?['effectVersion'] ?? giftData?['version'] ?? 1}'),
          eventId: message.id.isNotEmpty ? message.id : null,
          effectRaw: giftData,
          onComplete: () {
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
      );
    } finally {
      _isGiftAnimationVisible = false;
      _showNextGiftAnimation();
    }
  }

  void _showGroupGiftPicker() {
    GroupGiftSheet.show(
      context,
      chatRoomId: _currentRoom.id,
      participantIds: _currentRoom.participants,
      onSent: (gift, currency, price, receiver) async {
        final giftMap = <String, dynamic>{...gift.data(), 'id': gift.id};
        final message = MessageModel(
          id: '',
          senderId: _currentUserId,
          text: currency == 'stars' ? '⭐ هدية' : '🍎 هدية',
          timestamp: DateTime.now(),
          type: MessageType.gift,
          giftId: gift.id,
          giftName: gift.data()['name'] as String?,
          giftImage: gift.data()['imageUrl'] as String?,
          giftPrice: price,
          giftType: gift.data()['giftType'] as String? ??
              gift.data()['type'] as String?,
          giftReceiverId: receiver.uid,
          giftReceiverName: receiver.name,
          replyToId: _replyingTo?.id,
          replyToText: _replyingTo?.text,
        );
        try {
          await _firestoreService.sendGroupGift(
            roomId: _currentRoom.id,
            senderId: _currentUserId,
            receiverId: receiver.uid,
            receiverName: receiver.name,
            gift: giftMap,
            currency: currency,
            price: price,
          );
        } catch (_) {
          // fallback: إرسال الرسالة فقط إن فشل التحديث الإضافي
          await _firestoreService.sendMessage(_currentRoom.id, message);
        }
        if (UserSettingsService.soundEffectsEnabled) { _sfxPlayer.play(AssetSource('sounds/sent.mp3')); }
        setState(() => _replyingTo = null);
        _showGiftAnimationForMessage(message, isSender: true);
      },
    );
  }

  // --- خيارات الرسالة ---

  void _showMessageOptions(MessageModel message) {
    final isMe = message.senderId == _currentUserId;
    final isAdmin = _currentRoom.admins?.contains(_currentUserId) ?? false;
    final canDeleteEveryone = isMe || isAdmin;
    final isPinned = _currentRoom.pinnedMessages.contains(message.id);
    final hasText = message.text.trim().isNotEmpty &&
        message.type == MessageType.text &&
        !message.isDeleted;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 10),
            _optionTile(
                Icons.reply_rounded, 'رد', AppTheme.royalGold, () {
              Navigator.pop(ctx);
              setState(() => _replyingTo = message);
            }),
            if (hasText)
              _optionTile(Icons.copy_rounded, 'نسخ', Colors.white70, () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: message.text));
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ النص ✅')));
              }),
            _optionTile(Icons.forward_rounded, 'تحويل', Colors.white70, () {
              Navigator.pop(ctx);
              _showForwardPicker(message);
            }),
            _optionTile(
                isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                isPinned ? 'إلغاء التثبيت' : 'تثبيت الرسالة',
                Colors.white70, () {
              Navigator.pop(ctx);
              _firestoreService.togglePinChatMessage(
                  _currentRoom.id, message.id, !isPinned);
            }),
            if (isMe && message.type == MessageType.text && !message.isDeleted)
              _optionTile(Icons.edit_rounded, 'تعديل', AppTheme.royalGold, () {
                Navigator.pop(ctx);
                setState(() => _editingMessage = message);
                _messageController.text = message.text;
              }),
            if (canDeleteEveryone || isMe)
              _optionTile(Icons.delete_outline_rounded, 'حذف',
                  Colors.redAccent, () {
                Navigator.pop(ctx);
                _showDeleteOptions(message, isAdmin: isAdmin);
              }),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _optionTile(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: const TextStyle(color: Colors.white)),
      onTap: onTap,
    );
  }

  void _showDeleteOptions(MessageModel message, {required bool isAdmin}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline,
                  color: Colors.white70),
              title: const Text('حذف لدي فقط',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _firestoreService.deleteMessage(_currentRoom.id, message.id,
                    userId: _currentUserId, deleteForEveryone: false);
              },
            ),
            if (isAdmin || message.senderId == _currentUserId)
              ListTile(
                leading: const Icon(Icons.delete_forever,
                    color: Colors.redAccent),
                title: const Text('حذف للجميع',
                    style: TextStyle(color: Colors.redAccent)),
                subtitle: isAdmin && message.senderId != _currentUserId
                    ? const Text('صلاحية المشرف',
                        style: TextStyle(color: Colors.white38, fontSize: 10))
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  _firestoreService.deleteMessage(_currentRoom.id, message.id,
                      userId: _currentUserId, deleteForEveryone: true);
                },
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  void _showForwardPicker(MessageModel message) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => StableStreamBuilder<List<ChatRoomModel>>(
        stream: _firestoreService.streamChatRooms(_currentUserId),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final rooms = snap.data!
              .where((r) => r.id != _currentRoom.id)
              .toList();
          if (rooms.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                  child: Text('لا توجد محادثات أخرى',
                      style: TextStyle(color: Colors.white38))),
            );
          }
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(15),
                  child: Text('تحويل الرسالة إلى',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold)),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: rooms.length,
                    itemBuilder: (context, i) {
                      final r = rooms[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.white10,
                          child: Icon(
                              r.isGroup ? Icons.groups : Icons.person,
                              color: AppTheme.royalGold),
                        ),
                        title: Text(
                            r.isGroup
                                ? (r.groupName ?? 'مجموعة')
                                : 'محادثة',
                            style: const TextStyle(color: Colors.white)),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await _firestoreService.forwardMessage(
                              _currentRoom.id,
                              message.id,
                              r.id,
                              _currentUserId);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('تم التحويل ✅')));
                          }
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPinnedBar() {
    final pinned = _topPinnedMessage!;
    final isMine = pinned.senderId == _currentUserId;
    final preview = pinned.isDeleted
        ? 'رسالة محذوفة'
        : (pinned.text.isNotEmpty
            ? pinned.text
            : pinned.type == MessageType.image
                ? '📷 صورة'
                : pinned.type == MessageType.audio
                    ? '🎤 رسالة صوتية'
                    : 'مرفق');
    return GestureDetector(
      onTap: () {
        // إلغاء التثبيت من الشريط لأي مشارك
        _firestoreService.togglePinChatMessage(
            _currentRoom.id, pinned.id, false);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: AppTheme.royalGold.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.push_pin, color: AppTheme.royalGold, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text('📌 $preview',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ),
            Text(isMine ? 'رسالتك' : 'مثبتة',
                style: const TextStyle(color: Colors.white24, fontSize: 10)),
          ],
        ),
      ),
    );
  }

  Widget _buildSystemMessage(MessageModel message) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(message.text,
            style: const TextStyle(color: Colors.white38, fontSize: 11),
            textAlign: TextAlign.center),
      ),
    );
  }

  void _showGroupInfo() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _GroupInfoSheet(
          roomId: _currentRoom.id,
          currentUserId: _currentUserId,
          firestoreService: _firestoreService),
    );
  }

  void _openPiP(String videoUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProfessionalVideoPlayer(videoUrl: videoUrl),
      ),
    );
  }

  /// أسماء الأعضاء الذين يكتبون حالياً
  List<String> get _typingNames {
    final ids = _currentRoom.typingStatus.entries
        .where((e) => e.value && e.key != _currentUserId)
        .map((e) => e.key)
        .toList();
    return ids
        .map((id) => _senderProfileCache[id]?.name ?? 'عضو')
        .toList();
  }

  bool get _isMuted => _currentRoom.mutedBy[_currentUserId] == true;

  @override
  Widget build(BuildContext context) {
    return FeatureLockWrapper(
      lockField: 'isChatLocked',
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
        backgroundColor: const Color(0xFF0F0F0F),
        appBar: AppBar(
          backgroundColor: Colors.black.withValues(alpha: 0.5),
          elevation: 0,
          flexibleSpace: ClipRect(
              child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(color: Colors.transparent))),
          leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Colors.white, size: 20),
              onPressed: () => Navigator.pop(context)),
          title: InkWell(
            onTap: _showGroupInfo,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundImage: (_currentRoom.groupImage != null &&
                          _currentRoom.groupImage!.isNotEmpty &&
                          Uri.tryParse(_currentRoom.groupImage!)
                                  ?.host
                                  .isNotEmpty ==
                              true)
                      ? CachedNetworkImageProvider(_currentRoom.groupImage!)
                      : null,
                  child: (_currentRoom.groupImage == null ||
                          _currentRoom.groupImage!.isEmpty)
                      ? const Icon(Icons.groups, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_currentRoom.groupName ?? 'مجموعة',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis),
                      if (_typingNames.isNotEmpty)
                        Text('يكتب ${_typingNames.join('، ')}...',
                            style: const TextStyle(
                                color: AppTheme.royalGold, fontSize: 10),
                            overflow: TextOverflow.ellipsis)
                      else
                        Text('${_currentRoom.participants.length} عضو',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 10)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (_isMuted)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Icon(Icons.notifications_off_rounded,
                    color: Colors.white38, size: 18),
              ),
            IconButton(
                icon: const Icon(Icons.search_rounded, color: Colors.white),
                onPressed: () => setState(() => _isSearching = !_isSearching)),
            IconButton(
                icon:
                    const Icon(Icons.more_vert_rounded, color: Colors.white70),
                onPressed: _showGroupInfo),
          ],
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: _currentRoom.wallpaperUrl != null
                  ? SmartCachedImage(
                      imageUrl: _currentRoom.wallpaperUrl!, fit: BoxFit.cover)
                  : AppTheme.background(child: const SizedBox()),
            ),
            Positioned.fill(
                child: Container(
                    color: Colors.black.withValues(
                        alpha: _currentRoom.wallpaperUrl != null ? 0.4 : 0))),
            Column(
              children: [
                StableStreamBuilder<DocumentSnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('users')
                        .doc(_currentUserId)
                        .snapshots(),
                    builder: (context, snapshot) {
                      final data =
                          snapshot.data?.data() as Map<String, dynamic>?;
                      final String vipRank = data?['vipRank'] ?? '';
                      if (vipRank.isNotEmpty) {
                        return const SizedBox.shrink(); // لا إعلانات للـ VIP
                      }

                      return const SizedBox.shrink();
                    }),
                if (_isSearching) _buildSearchField(),
                if (_topPinnedMessage != null) _buildPinnedBar(),
                if (_editingMessage != null) _buildEditPreview(),
                Expanded(child: _buildMessagesList()),
                if (_replyingTo != null) _buildReplyPreview(),
                _buildMessageInput(),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          border: const Border(bottom: BorderSide(color: Colors.white10))),
      child: TextField(
        autofocus: true,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
            hintText: 'بحث في الرسائل...',
            hintStyle: TextStyle(color: Colors.white24),
            border: InputBorder.none),
        onChanged: (val) => setState(() => _searchQuery = val),
      ),
    );
  }

  Widget _buildReplyPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.8),
          border: const Border(
              top: BorderSide(color: AppTheme.royalGold, width: 0.5))),
      child: Row(
        children: [
          const Icon(Icons.reply_rounded, color: AppTheme.royalGold, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('الرد على الرسالة',
                    style: TextStyle(
                        color: AppTheme.royalGold,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
                Text(_replyingTo!.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
              ])),
          IconButton(
              icon: const Icon(Icons.close, size: 18, color: Colors.white38),
              onPressed: () => setState(() => _replyingTo = null)),
        ],
      ),
    );
  }

  Widget _buildEditPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.8),
          border: const Border(
              top: BorderSide(color: Colors.blueAccent, width: 0.5))),
      child: Row(
        children: [
          const Icon(Icons.edit_rounded, color: Colors.blueAccent, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('تعديل الرسالة',
                    style: TextStyle(
                        color: Colors.blueAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
                Text(_editingMessage!.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
              ])),
          IconButton(
              icon: const Icon(Icons.close, size: 18, color: Colors.white38),
              onPressed: () {
                _messageController.clear();
                setState(() => _editingMessage = null);
              }),
        ],
      ),
    );
  }

  /// يجلب ملفات المرسلين العامة دفعة واحدة عند ظهور مرسلين جدد
  void _ensureSenderProfiles(List<MessageModel> messages) {
    _ensureUserProfiles(messages.map((m) => m.senderId));
  }

  /// يحمّل الملفات العامة لمجموعة معرفات (مرسلون أو أعضاء يكتبون)
  void _ensureUserProfiles(Iterable<String> ids) {
    final missing = ids
        .where((id) =>
            id.isNotEmpty &&
            id != _currentUserId &&
            !_senderProfileCache.containsKey(id) &&
            !_senderProfileLoading.contains(id))
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    for (final id in missing) {
      _senderProfileLoading.add(id);
    }
    _firestoreService.getPublicUserProfiles(missing).then((profiles) {
      if (!mounted) return;
      setState(() {
        _senderProfileCache.addAll(profiles);
        _senderProfileLoading.removeAll(missing);
      });
    }).catchError((_) {
      if (mounted) _senderProfileLoading.removeAll(missing);
    });
  }

  Widget _buildMessagesList() {
    return StableStreamBuilder<List<MessageModel>>(
      stream: _firestoreService.streamMessages(_currentRoom.id,
          limit: _messageLimit, userId: _currentUserId),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: AppTheme.royalGold));
        }
        var messages = snapshot.data!;
        if (_searchQuery.isNotEmpty) {
          messages =
              messages.where((m) => m.text.contains(_searchQuery)).toList();
        }
        _ensureSenderProfiles(messages);

        return ListView.builder(
          controller: _scrollController,
          reverse: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
          itemCount: messages.length,
          itemBuilder: (context, index) {
            final message = messages[index];
            if (message.isSystem) {
              return _buildSystemMessage(message);
            }
            final isMe = message.senderId == _currentUserId;
            final senderProfile = _senderProfileCache[message.senderId];
            final avatar = senderProfile?.profilePic;
            final name = senderProfile?.name;
            final chatBubble = senderProfile?.chatBubble;

            return FutureBuilder<DocumentSnapshot>(
              future: FirebaseFirestore.instance
                  .collection('users')
                  .doc(_currentUserId)
                  .get(),
              builder: (context, currentUserSnap) {
                    String? myChatBubble;
                    if (currentUserSnap.hasData &&
                        currentUserSnap.data!.exists) {
                      final data =
                          currentUserSnap.data!.data() as Map<String, dynamic>?;
                      myChatBubble = data?['chatBubble'];
                    }

                    if (message.text.startsWith('POST_CARD|')) {
                      return _buildPostCardWidget(message, isMe);
                    }
                    if (message.text.startsWith('REEL_CARD|')) {
                      return _buildReelCardWidget(message, isMe);
                    }

                    return ChatMessageBubble(
                      message: message,
                      isMe: isMe,
                      senderAvatar: isMe ? null : avatar,
                      senderName: isMe ? null : name,
                      myChatBubble: myChatBubble,
                      otherChatBubble: chatBubble,
                      onAvatarTap: isMe
                          ? null
                          : () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      UserProfilePage(userId: message.senderId),
                                ),
                              );
                            },
                      onReply: () => setState(() => _replyingTo = message),
                      onEdit: () {
                        setState(() => _editingMessage = message);
                        _messageController.text = message.text;
                      },
                      onForward: () => _showForwardPicker(message),
                      onLongPress: () => _showMessageOptions(message),
                      onTap: () {
                        if (message.type == MessageType.gift) {
                          _showGiftAnimationForMessage(message,
                              isSender: isMe);
                        }
                      },
                      onDoubleTap: () {
                        _firestoreService.addReaction(
                            _currentRoom.id, message.id, _currentUserId, '❤️');
                      },
                      onVideoTap: (url) => _openPiP(url),
                      onImageTap: (url) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                FullScreenImageViewer(imageUrl: url),
                          ),
                        );
                      },
                      isPlaying: _playingAudioUrl == message.audioUrl,
                      onPlayVoice: message.audioUrl != null
                          ? () => _playVoice(message.audioUrl!)
                          : null,
                      currentPosition: _playingAudioUrl == message.audioUrl
                          ? _audioPosition
                          : null,
                    );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildPostCardWidget(MessageModel message, bool isMe) {
    final parts = message.text.split('|');
    if (parts.length < 5) return const SizedBox.shrink();
    return PostCardMessage(
      isMe: isMe,
      isSelected: false,
      postId: parts[1],
      author: parts[2],
      content: parts[3],
      imageUrl: parts[4],
      onLongPress: () => _showMessageOptions(message),
      onTap: () {
        if (parts[1].isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => SinglePostPage(postId: parts[1]),
            ),
          );
        }
      },
    );
  }

  Widget _buildReelCardWidget(MessageModel message, bool isMe) {
    final parts = message.text.split('|');
    if (parts.length < 5) return const SizedBox.shrink();
    return ReelCardMessage(
      isMe: isMe,
      isSelected: false,
      reelId: parts[1],
      author: parts[2],
      caption: parts[3],
      thumbnailUrl: parts[4],
      onLongPress: () => _showMessageOptions(message),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const ReelsFeedPage(initialIndex: 0),
          ),
        );
      },
    );
  }

  Widget _buildMessageInput() {
    return ListenableBuilder(
      listenable: _recordingService,
      builder: (builderContext, child) {
        if (_recordingService.isRecording) {
          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(builderContext).padding.bottom + 10,
              left: 12,
              right: 12,
              top: 10,
            ),
            color: Colors.black87,
            child: VoiceRecordingBar(
              recordingService: _recordingService,
              onCancel: () {
                debugPrint('[GroupChatPage] Cancel button pressed');
                _recordingService.cancelRecording();
                setState(() {});
              },
              onSend: () async {
                try {
                  final duration = _recordingService.recordingDuration;
                  final url = await _recordingService
                      .stopAndUploadRecording(_currentRoom.id);
                  if (mounted) {
                    await _sendVoiceMessage(url, duration);
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('خطأ: $e'),
                        backgroundColor: Colors.red[700],
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                } finally {
                  if (mounted) {
                    _recordingService.resetRecording();
                    setState(() {});
                  }
                }
              },
            ),
          );
        }

        final hasText = _messageController.text.trim().isNotEmpty;

        return Column(
          children: [
            if (_showEmojiPicker)
              Container(
                height: 250,
                color: Colors.black,
                child: emoji.EmojiPicker(
                  onEmojiSelected: (emoji.Category? category, emoji.Emoji emoji) {
                    _messageController.text += emoji.emoji;
                    _messageController.selection = TextSelection.fromPosition(
                      TextPosition(offset: _messageController.text.length),
                    );
                  },
                  config: const emoji.Config(
                    height: 250,
                    checkPlatformCompatibility: true,
                    emojiViewConfig: emoji.EmojiViewConfig(
                      emojiSizeMax: 32,
                      columns: 8,
                    ),
                  ),
                ),
              ),
            ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).padding.bottom + 10,
                    left: 12,
                    right: 12,
                    top: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline_rounded,
                            color: AppTheme.royalGold),
                        onPressed: _showAttachmentMenu,
                      ),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(25),
                          ),
                          child: SocialAutocompleteField(
                            controller: _messageController,
                            onChanged: _onTextChanged,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 15),
                            decoration: const InputDecoration(
                              hintText: 'اكتب رسالة...',
                              hintStyle: TextStyle(
                                  color: Colors.white24, fontSize: 15),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: Icon(
                          _showEmojiPicker
                              ? Icons.keyboard_rounded
                              : Icons.emoji_emotions_outlined,
                          color: Colors.white70,
                        ),
                        onPressed: () {
                          setState(() {
                            _showEmojiPicker = !_showEmojiPicker;
                          });
                        },
                      ),
                      if (!hasText)
                        VoiceRecordingButton(
                          recordingService: _recordingService,
                          roomId: _currentRoom.id,
                          onRecordingStart: () {
                            setState(() {});
                          },
                          onRecordingSent: _sendVoiceMessage,
                          onRecordingCancelled: () {
                            setState(() {});
                          },
                          onError: (errorMessage) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(errorMessage)),
                            );
                          },
                        )
                      else
                        IconButton(
                          icon: const Icon(Icons.send_rounded,
                              color: AppTheme.royalGold),
                          onPressed: _sendMessage,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showAttachmentMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetContext).padding.bottom + 16,
              top: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _mediaOption(Icons.image_rounded, 'صور',
                  const Color(0xFF4CAF50), _uploadAndSendImage),
              _mediaOption(Icons.videocam_rounded, 'فيديو',
                  AppTheme.royalGold, _pickAndSendVideo),
              _mediaOption(Icons.attach_file_rounded, 'ملف',
                  const Color(0xFF2196F3), _pickAndSendFile),
              _mediaOption(Icons.location_on_rounded, 'موقع',
                  const Color(0xFFF44336), _sendLocationMessage),
              _mediaOption(Icons.card_giftcard_rounded, 'هدية',
                  AppTheme.royalGold, _showGroupGiftPicker),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mediaOption(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
              radius: 30,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(icon, color: color, size: 30)),
          const SizedBox(height: 8),
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }
}

class _EditGroupNameDialog extends StatefulWidget {
  final ChatRoomModel room;

  const _EditGroupNameDialog({required this.room});

  @override
  State<_EditGroupNameDialog> createState() => _EditGroupNameDialogState();
}

class _EditGroupNameDialogState extends State<_EditGroupNameDialog> {
  late final TextEditingController _controller;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.room.groupName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection('chatRooms')
          .doc(widget.room.id)
          .update({'groupName': name});
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تعديل اسم المجموعة')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A1A),
      title: const Text('تعديل اسم المجموعة',
          style: TextStyle(color: Colors.white)),
      content: TextField(
        controller: _controller,
        enabled: !_isSaving,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          hintText: 'اسم جديد للمجموعة',
          hintStyle: TextStyle(color: Colors.white24),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: _isSaving ? null : _save,
          child: const Text('حفظ',
              style: TextStyle(color: AppTheme.royalGold)),
        ),
      ],
    );
  }
}

class _GroupInfoSheet extends StatefulWidget {
  final String roomId;
  final String currentUserId;
  final FirestoreService firestoreService;

  const _GroupInfoSheet(
      {required this.roomId,
      required this.currentUserId,
      required this.firestoreService});

  @override
  State<_GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<_GroupInfoSheet> {
  String _myName = '';

  bool _isAdmin(ChatRoomModel room) =>
      room.admins?.contains(widget.currentUserId) ?? false;
  bool _isOwner(ChatRoomModel room) =>
      room.createdBy == widget.currentUserId;
  bool _isMuted(ChatRoomModel room) =>
      room.mutedBy[widget.currentUserId] == true;
  bool _canDeleteGroup(ChatRoomModel room) =>
      _isAdmin(room) &&
      (room.createdBy == null || _isOwner(room));
  // إدارة الأدوار (ترقية/تخفيض/إزالة مسؤولين) للمالك فقط —
  // المجموعات القديمة بلا createdBy يسمح فيها لأي أدمن
  bool _canManageRoles(ChatRoomModel room) =>
      _isOwner(room) ||
      (room.createdBy == null && _isAdmin(room));
  bool _isSoleAdmin(ChatRoomModel room) =>
      _isAdmin(room) && (room.admins?.length ?? 0) <= 1;

  @override
  void initState() {
    super.initState();
    BlockedUsersService.instance.ensureLoaded();
    widget.firestoreService.getUserData(widget.currentUserId).then((data) {
      final name = data?['name']?.toString() ?? '';
      if (name.isNotEmpty && mounted) setState(() => _myName = name);
    });
  }

  String _displayName(String uid, UserModel? user) =>
      user?.name.isNotEmpty == true ? user!.name : 'عضو';

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(
            color: Color(0xFF121212),
            borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
        child: StableStreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('chatRooms')
              .doc(widget.roomId)
              .snapshots(),
          builder: (context, snap) {
            if (!snap.hasData || !snap.data!.exists) {
              return const Center(child: CircularProgressIndicator());
            }
            final raw = snap.data!.data() as Map<String, dynamic>;
            final room =
                ChatRoomModel.fromMap(raw, snap.data!.id);
            final isAdmin = _isAdmin(room);
            final createdAt =
                (raw['createdAt'] as Timestamp?)?.toDate();

            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(20),
              children: [
                // ---- صورة وهوية المجموعة ----
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                          radius: 60,
                          backgroundColor: Colors.white10,
                          backgroundImage: _validImage(room.groupImage)
                              ? CachedNetworkImageProvider(room.groupImage!)
                              : null,
                          child: !hasGroupImage(room)
                              ? const Icon(Icons.groups,
                                  size: 60, color: Colors.white24)
                              : null),
                      if (isAdmin)
                        Positioned(
                            bottom: 0,
                            right: 0,
                            child: CircleAvatar(
                                backgroundColor: AppTheme.royalGold,
                                radius: 18,
                                child: IconButton(
                                    icon: const Icon(Icons.camera_alt,
                                        size: 18, color: Colors.black),
                                    onPressed: () =>
                                        _changeGroupImage(context)))),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // ---- الاسم ----
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(room.groupName ?? 'المجموعة',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold)),
                    ),
                    if (isAdmin)
                      IconButton(
                          icon: const Icon(Icons.edit,
                              color: AppTheme.royalGold, size: 20),
                          onPressed: () =>
                              _showEditGroupNameDialog(context, room)),
                  ],
                ),
                // ---- الوصف ----
                GestureDetector(
                  onTap: isAdmin
                      ? () => _showEditDescriptionDialog(context, room)
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 30),
                    child: Column(
                      children: [
                        Text(
                          (room.groupDescription?.isNotEmpty == true)
                              ? room.groupDescription!
                              : (isAdmin
                                  ? 'اضغط لإضافة وصف للمجموعة ✏️'
                                  : 'لا يوجد وصف'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: (room.groupDescription?.isNotEmpty ==
                                          true)
                                      ? Colors.white70
                                      : Colors.white24,
                              fontSize: 13,
                              fontStyle:
                                  room.groupDescription?.isNotEmpty == true
                                      ? FontStyle.normal
                                      : FontStyle.italic),
                        ),
                        if (createdAt != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'أُنشئت في ${_formatDate(createdAt)}',
                              style: const TextStyle(
                                  color: Colors.white24, fontSize: 10),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ---- الأعضاء ----
                _sectionTitle('الأعضاء (${room.participants.length})'),
                const SizedBox(height: 10),
                ...room.participants.map((uid) =>
                    _buildMemberTile(room, uid, isAdmin)),
                const SizedBox(height: 20),

                // ---- إجراءات الأدمن ----
                if (isAdmin) ...[
                  _sectionTitle('إدارة المجموعة'),
                  const SizedBox(height: 6),
                  ListTile(
                      leading: const Icon(Icons.person_add_alt_1_rounded,
                          color: Colors.green),
                      title: const Text('إضافة أعضاء جدد',
                          style: TextStyle(color: Colors.white)),
                      subtitle: const Text('من قائمة أصدقائك',
                          style: TextStyle(
                              color: Colors.white38, fontSize: 11)),
                      onTap: () => _showAddMembersDialog(context, room)),
                  ListTile(
                      leading: const Icon(Icons.photo_camera_rounded,
                          color: AppTheme.royalGold),
                      title: const Text('تغيير صورة المجموعة',
                          style: TextStyle(color: Colors.white)),
                      onTap: () => _changeGroupImage(context)),
                  ListTile(
                      leading: const Icon(Icons.wallpaper_rounded,
                          color: AppTheme.royalGold),
                      title: const Text('خلفية الدردشة — من الاستوديو',
                          style: TextStyle(color: Colors.white)),
                      subtitle: Text(
                        room.wallpaperUrl != null &&
                                room.wallpaperUrl!.isNotEmpty
                            ? 'خلفية مخصصة مفعّلة'
                            : 'الافتراضية',
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 11)),
                      onTap: () => _showWallpaperOptions(context, room)),
                  ListTile(
                      leading: const Icon(Icons.delete_sweep_rounded,
                          color: Colors.orangeAccent),
                      title: const Text('مسح جميع الرسائل',
                          style: TextStyle(color: Colors.white)),
                      subtitle: const Text('يحذف الرسائل للجميع',
                          style: TextStyle(
                              color: Colors.white38, fontSize: 11)),
                      onTap: () => _confirmClearChat(context, room)),
                ],

                _sectionTitle('تفضيلاتي'),
                const SizedBox(height: 6),
                SwitchListTile(
                  secondary:
                      const Icon(Icons.notifications_off_rounded,
                          color: Colors.white70),
                  title: const Text('كتم إشعارات المجموعة',
                      style: TextStyle(color: Colors.white)),
                  subtitle: const Text('لن تصلك تنبيهات رسائل هذه المجموعة',
                      style: TextStyle(
                          color: Colors.white38, fontSize: 11)),
                  value: _isMuted(room),
                  activeThumbColor: AppTheme.royalGold,
                  onChanged: (v) => widget.firestoreService
                      .setGroupMuted(widget.roomId, widget.currentUserId, v),
                ),
                const SizedBox(height: 16),

                // ---- المغادرة / الحذف ----
                if (_isSoleAdmin(room))
                  _dangerTile(
                    icon: Icons.delete_forever_rounded,
                    label: 'أنت المسؤول الوحيد — حذف المجموعة',
                    subtitle: 'سيتم حذف المجموعة ورسائلها نهائياً للجميع',
                    onTap: () => _confirmDeleteGroup(context, room),
                  )
                else ...[
                  _dangerTile(
                    icon: Icons.exit_to_app_rounded,
                    label: 'مغادرة المجموعة',
                    subtitle: 'يمكنك العودة إليها بدعوة جديدة فقط',
                    onTap: () => _confirmExit(context, room),
                  ),
                  if (_canDeleteGroup(room))
                    _dangerTile(
                      icon: Icons.delete_forever_rounded,
                      label: 'حذف المجموعة نهائياً',
                      subtitle: 'سيتم حذف المجموعة ورسائلها لجميع الأعضاء',
                      onTap: () => _confirmDeleteGroup(context, room),
                    ),
                ],
                const SizedBox(height: 20),
              ],
            );
          },
        ),
      ),
    );
  }

  bool hasGroupImage(ChatRoomModel room) =>
      room.groupImage != null &&
      room.groupImage!.isNotEmpty &&
      _validImage(room.groupImage);

  bool _validImage(String? url) =>
      url != null &&
      url.isNotEmpty &&
      Uri.tryParse(url)?.host.isNotEmpty == true;

  String _formatDate(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  Widget _sectionTitle(String title) {
    return Text(title,
        style: const TextStyle(
            color: AppTheme.royalGold,
            fontSize: 14,
            fontWeight: FontWeight.bold));
  }

  Widget _dangerTile(
      {required IconData icon,
      required String label,
      String? subtitle,
      required VoidCallback onTap}) {
    return ListTile(
      leading: Icon(icon, color: Colors.redAccent),
      title: Text(label,
          style: const TextStyle(color: Colors.redAccent)),
      subtitle: subtitle != null
          ? Text(subtitle,
              style: const TextStyle(
                  color: Colors.white38, fontSize: 11))
          : null,
      onTap: onTap,
    );
  }

  Widget _buildMemberTile(
      ChatRoomModel room, String uid, bool isAdmin) {
    final isMemberAdmin = room.admins?.contains(uid) ?? false;
    final isOwner = room.createdBy == uid;
    final canManage = isAdmin && uid != widget.currentUserId;
    final canTouchRoles =
        _canManageRoles(room) && uid != widget.currentUserId;
    final canRemoveMember = canManage &&
        (!isMemberAdmin || _canManageRoles(room)) &&
        !isOwner;
    // أي عضو يمكنه حظر/إبلاغ عن أي عضو آخر — الإدارة إضافية
    final showMenu = uid != widget.currentUserId;

    return StableStreamBuilder<UserModel>(
      stream: widget.firestoreService.streamPublicUserData(uid),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final user = snap.data!;
        final name = _displayName(uid, user);
        return ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => UserProfilePage(userId: uid)),
          ),
          leading: CircleAvatar(
              backgroundImage: _validImage(user.profilePic)
                  ? CachedNetworkImageProvider(user.profilePic)
                  : null),
          title: Row(
            children: [
              Flexible(
                child: Text(name,
                    style: const TextStyle(color: Colors.white),
                    overflow: TextOverflow.ellipsis),
              ),
              if (isOwner) ...[
                const SizedBox(width: 6),
                const Icon(Icons.workspace_premium,
                    size: 14, color: AppTheme.royalGold),
              ],
            ],
          ),
          subtitle: Text(
              isOwner
                  ? 'المالك'
                  : isMemberAdmin
                      ? 'مسؤول'
                      : 'عضو',
              style: TextStyle(
                  color: (isOwner || isMemberAdmin)
                      ? AppTheme.royalGold
                      : Colors.white38,
                  fontSize: 11)),
          trailing: showMenu
              ? PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert,
                      color: Colors.white38, size: 20),
                  color: const Color(0xFF1A1A1A),
                  onSelected: (v) =>
                      _onMemberAction(context, room, uid, name, v),
                  itemBuilder: (_) => [
                    if (canTouchRoles && !isMemberAdmin)
                      const PopupMenuItem(
                        value: 'promote',
                        child: Text('ترقية إلى مسؤول',
                            style: TextStyle(color: Colors.white)),
                      ),
                    if (canTouchRoles && isMemberAdmin && !isOwner)
                      const PopupMenuItem(
                        value: 'demote',
                        child: Text('تخفيض إلى عضو',
                            style: TextStyle(color: Colors.white)),
                      ),
                    if (canRemoveMember)
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('إزالة من المجموعة',
                            style: TextStyle(color: Colors.redAccent)),
                      ),
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('إبلاغ عن العضو',
                          style: TextStyle(color: Colors.orangeAccent)),
                    ),
                    PopupMenuItem(
                      value: BlockedUsersService.instance.isBlockedByMe(uid)
                          ? 'unblock'
                          : 'block',
                      child: Text(
                          BlockedUsersService.instance.isBlockedByMe(uid)
                              ? 'إلغاء الحظر'
                              : 'حظر',
                          style:
                              const TextStyle(color: Colors.redAccent)),
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }

  void _onMemberAction(BuildContext context, ChatRoomModel room,
      String uid, String name, String action) async {
    switch (action) {
      case 'promote':
        await widget.firestoreService
            .setGroupAdmin(widget.roomId, uid, true);
        await widget.firestoreService.addGroupSystemMessage(
            widget.roomId, 'رقّى ${_myName.isEmpty ? 'مشرف' : _myName} $name إلى مسؤول',
            widget.currentUserId);
        break;
      case 'demote':
        await widget.firestoreService
            .setGroupAdmin(widget.roomId, uid, false);
        await widget.firestoreService.addGroupSystemMessage(
            widget.roomId, 'خفّض ${_myName.isEmpty ? 'مشرف' : _myName} رتبة $name إلى عضو',
            widget.currentUserId);
        break;
      case 'remove':
        await widget.firestoreService
            .manageGroupMember(widget.roomId, uid, false);
        await widget.firestoreService.addGroupSystemMessage(
            widget.roomId, 'أزال ${_myName.isEmpty ? 'مشرف' : _myName} $name من المجموعة',
            widget.currentUserId);
        break;
      case 'report':
        await widget.firestoreService.reportEntity(
          reporterId: widget.currentUserId,
          targetId: uid,
          type: 'user',
          reason: 'Report from group member',
          content: 'Group member: $name',
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('تم إرسال البلاغ للإدارة 🛡️')));
        }
        return;
      case 'block':
      case 'unblock':
        final block = action == 'block';
        if (block) {
          await widget.firestoreService
              .blockUser(widget.currentUserId, uid);
        } else {
          await widget.firestoreService
              .unblockUser(widget.currentUserId, uid);
        }
        await BlockedUsersService.instance.refresh();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(block
                  ? 'تم حظر $name — لن يظهر محتواه لك بعد الآن 🚫'
                  : 'تم إلغاء حظر $name ✅')));
        }
        return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(action == 'remove'
              ? 'تمت إزالة $name'
              : 'تم تحديث صلاحيات $name ✅')));
    }
  }

  Future<void> _changeGroupImage(BuildContext context) async {
    final picker = ImagePicker();
    final image =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 60);
    if (image == null) return;

    try {
      final bytes = await image.readAsBytes();
      final mimeType = guessUploadMimeType(image.name);
      final parts = image.name.split('.');
      final extension = parts.length > 1
          ? parts.last.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')
          : 'jpg';
      final ref = FirebaseStorage.instance.ref().child(
          'group_pics/${widget.roomId}/cover_${DateTime.now().millisecondsSinceEpoch}.${extension.isEmpty ? 'jpg' : extension}');
      await ref.putData(bytes, SettableMetadata(contentType: mimeType));
      final url = await ref.getDownloadURL();
      await widget.firestoreService
          .updateGroupInfo(widget.roomId, imageUrl: url);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تحديث صورة المجموعة بنجاح ✅')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('فشل تحديث الصورة — تحقق من اتصالك أو صلاحيات الرفع'),
            backgroundColor: Colors.redAccent));
      }
    }
  }

  void _showWallpaperOptions(BuildContext context, ChatRoomModel room) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.auto_awesome,
                  color: Colors.amber),
              title: const Text('من الاستوديو — ثيمات جاهزة',
                  style: TextStyle(color: Colors.white)),
              subtitle: const Text('تصفح واطبق أو اشترِ خلفيات',
                  style: TextStyle(
                      color: Colors.white38, fontSize: 11)),
              onTap: () {
                Navigator.pop(ctx);
                ChatStudioSheet.show(context, widget.roomId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded,
                  color: Colors.white70),
              title: const Text('من المعرض — صورة من جهازي',
                  style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _pickWallpaperFromGallery(context);
              },
            ),
            if (room.wallpaperUrl != null &&
                room.wallpaperUrl!.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.format_color_reset_rounded,
                    color: Colors.redAccent),
                title: const Text('إزالة الخلفية',
                    style: TextStyle(color: Colors.redAccent)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await FirebaseFirestore.instance
                      .collection('chatRooms')
                      .doc(widget.roomId)
                      .update({
                    'wallpaperUrl': FieldValue.delete(),
                  });
                },
              ),
            const SizedBox(height:                 10),
          ],
        ),
      ),
    );
  }

  Future<void> _pickWallpaperFromGallery(BuildContext context) async {
    final picker = ImagePicker();
    final image =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (image == null) return;
    try {
      final bytes = await image.readAsBytes();
      final mimeType = guessUploadMimeType(image.name);
      final parts = image.name.split('.');
      final extension = parts.length > 1
          ? parts.last.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')
          : 'jpg';
      final ref = FirebaseStorage.instance.ref().child(
          'group_wallpapers/${widget.roomId}/custom_${DateTime.now().millisecondsSinceEpoch}.${extension.isEmpty ? 'jpg' : extension}');
      await ref.putData(bytes, SettableMetadata(contentType: mimeType));
      final url = await ref.getDownloadURL();
      await FirebaseFirestore.instance
          .collection('chatRooms')
          .doc(widget.roomId)
          .update({'wallpaperUrl': url});
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تحديث خلفية الدردشة بنجاح ✅')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('فشل رفع الخلفية — تحقق من اتصالك أو صلاحيات الرفع'),
            backgroundColor: Colors.redAccent));
      }
    }
  }

  void _showEditGroupNameDialog(BuildContext context, ChatRoomModel room) {
    showDialog(
      context: context,
      builder: (_) => _EditGroupNameDialog(room: room),
    );
  }

  void _showEditDescriptionDialog(
      BuildContext context, ChatRoomModel room) {
    final controller =
        TextEditingController(text: room.groupDescription ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('وصف المجموعة',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 300,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'اكتب وصفاً يظهر أسفل اسم المجموعة',
            hintStyle: TextStyle(color: Colors.white24),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء')),
          TextButton(
            onPressed: () async {
              await widget.firestoreService.updateGroupInfo(
                  widget.roomId,
                  description: controller.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ',
                style: TextStyle(color: AppTheme.royalGold)),
          ),
        ],
      ),
    );
  }

  void _showAddMembersDialog(BuildContext context, ChatRoomModel room) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (ctx) => StableStreamBuilder<List<UserModel>>(
        stream: widget.firestoreService.streamFriends(widget.currentUserId),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final friends = snap.data!
              .where((f) => !room.participants.contains(f.uid))
              .toList();
          if (friends.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                  child: Text('لا يوجد أصدقاء جدد لإضافتهم',
                      style: TextStyle(color: Colors.white38))),
            );
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('إضافة إلى المجموعة',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold))),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: friends.length,
                    itemBuilder: (context, i) => ListTile(
                      leading: CircleAvatar(
                          backgroundImage: _validImage(friends[i].profilePic)
                              ? CachedNetworkImageProvider(
                                  friends[i].profilePic)
                              : null),
                      title: Text(friends[i].name,
                          style: const TextStyle(color: Colors.white)),
                      trailing: const Icon(Icons.person_add_alt_1,
                          color: AppTheme.royalGold),
                      onTap: () async {
                        await widget.firestoreService.manageGroupMember(
                            widget.roomId, friends[i].uid, true);
                        await widget.firestoreService
                            .addGroupSystemMessage(
                                widget.roomId,
                                'أضاف ${_myName.isEmpty ? 'عضواً' : _myName} ${friends[i].name} إلى المجموعة',
                                widget.currentUserId);
                        if (context.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content:
                                  Text('تمت إضافة ${friends[i].name} ✅')));
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _confirmClearChat(BuildContext context, ChatRoomModel room) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('مسح الدردشة',
            style: TextStyle(color: Colors.white)),
        content: const Text(
            'سيتم حذف جميع الرسائل لجميع الأعضاء نهائياً. المجموعة نفسها ستبقى.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await widget.firestoreService
                    .clearChatMessages(widget.roomId);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('تم مسح الدردشة ✅')));
                }
              },
              child:
                  const Text('مسح', style: TextStyle(color: Colors.orange))),
        ],
      ),
    );
  }

  void _confirmExit(BuildContext context, ChatRoomModel room) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('مغادرة المجموعة',
            style: TextStyle(color: Colors.white)),
        content: const Text(
            'هل أنت متأكد من رغبتك في مغادرة هذه المجموعة؟ لن تصلك رسائلها بعد المغادرة.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await widget.firestoreService.manageGroupMember(
                    widget.roomId, widget.currentUserId, false);
                await widget.firestoreService.addGroupSystemMessage(
                    widget.roomId,
                    'غادر ${_myName.isEmpty ? 'عضو' : _myName} المجموعة',
                    widget.currentUserId);
                if (context.mounted) {
                  Navigator.pop(context); // إغلاق الشيت
                  Navigator.pop(context); // إغلاق صفحة المجموعة
                }
              },
              child:
                  const Text('مغادرة', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

  void _confirmDeleteGroup(BuildContext context, ChatRoomModel room) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('حذف المجموعة',
            style: TextStyle(color: Colors.white)),
        content: const Text(
            'سيتم حذف المجموعة وكل رسائلها نهائياً لجميع الأعضاء. لا يمكن التراجع عن هذا الإجراء.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await widget.firestoreService
                      .deleteGroupChat(widget.roomId);
                  if (context.mounted) {
                    Navigator.pop(context); // إغلاق الشيت
                    Navigator.pop(context); // إغلاق صفحة المجموعة
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('فشل حذف المجموعة ❌'),
                        backgroundColor: Colors.redAccent));
                  }
                }
              },
              child: const Text('حذف نهائي',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }
}
