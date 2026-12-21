import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/firestore_service.dart';
import '../models/user_model.dart';
import '../models/chat_model.dart';
import '../app_theme.dart';
import '../services/content_moderation_service.dart';
import 'diaries/single_post_page.dart';
import '../widgets/social_autocomplete_field.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class FamilyChatPage extends StatefulWidget {
  final String familyId;
  const FamilyChatPage({super.key, required this.familyId});

  @override
  State<FamilyChatPage> createState() => _FamilyChatPageState();
}

class _FamilyChatPageState extends State<FamilyChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirestoreService _firestoreService = FirestoreService();
  bool _showEmojiPicker = false;
  String _selectedRoom = 'general';

  MessageModel? _replyTo;

  final List<String> _emojis = [
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '🤎',
    '💔',
    '❤️‍🔥',
    '✨',
    '⭐',
    '🌟',
    '🔥',
    '💥',
    '🌹',
    '🌸',
    '💐',
    '🌻',
    '🌺',
    '🌷',
    '🥀',
    '🍃',
    '🍀',
    '🌿',
    '😊',
    '🥰',
    '😍',
    '😘',
    '🤴',
    '👸',
    '👑',
    '🍎',
    '👑',
    '✨',
    '😂',
    '🤣',
    '😎',
    '😇',
    '🦁',
    '🦅',
    '🏛️',
    '🛡️',
    '⚔️',
    '📜',
    '⭐',
    '💸',
    '🔥',
    '👑'
  ];

  final Map<String, String> _roomNames = {
    'general': 'الغرفة العامة',
    'war': 'غرفة الحروب',
    'strategy': 'غرفة الاستراتيجية',
    'social': 'غرفة الاجتماعية',
  };

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage(UserModel user) async {
    if (_messageController.text.trim().isEmpty) return;
    final text = _messageController.text.trim();
    final moderation = ContentModerationService.validateText(text);
    if (!moderation.allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(moderation.reason ?? 'المحتوى غير مسموح')));
      return;
    }
    _messageController.clear();
    await _db
        .collection('families')
        .doc(widget.familyId)
        .collection('messages')
        .add({
      'senderId': user.uid,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
      'senderName': user.name,
      'senderPic': user.profilePic,
      'replyTo':
          _replyTo != null ? {'text': _replyTo!.text, 'sender': 'عضو'} : null,
      'room': _selectedRoom,
      'reactions': {},
    });
    setState(() {
      _replyTo = null;
      _showEmojiPicker = false;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  void _addReaction(String messageId, String emoji) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;
    await _db
        .collection('families')
        .doc(widget.familyId)
        .collection('messages')
        .doc(messageId)
        .update({
      'reactions.${currentUser.uid}': emoji,
    });
  }

  Future<void> _reportFamilyMessage(
      String messageId, Map<String, dynamic> data) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _db.collection('reports').add({
      'reporterId': user.uid,
      'targetId': messageId,
      'type': 'family_message',
      'familyId': widget.familyId,
      'reason': 'بلاغ من دردشة العائلة',
      'content': data['text']?.toString() ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'new',
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال البلاغ للمراجعة ✅')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final userAuth = FirebaseAuth.instance.currentUser;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StableStreamBuilder<UserModel>(
          stream: userAuth != null
              ? _firestoreService.streamUserData(userAuth.uid)
              : null,
          builder: (context, userSnap) {
            if (!userSnap.hasData) {
              return const Scaffold(
                  body: Center(child: CircularProgressIndicator()));
            }
            final user = userSnap.data!;
            return Scaffold(
              backgroundColor: const Color(0xFF1A050E),
              appBar: _buildAppBar(),
              body: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF3D0B16),
                      Color(0xFF1A050E),
                      Color(0x00000000)
                    ],
                  ),
                ),
                child: Column(
                  children: [
                    _buildRoomSelector(),
                    Expanded(child: _buildMessagesList(user.uid)),
                    if (_replyTo != null) _buildReplyPreview(),
                    _buildMessageInput(user),
                    if (_showEmojiPicker) _buildEmojiPicker(),
                  ],
                ),
              ),
            );
          }),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      title: StableStreamBuilder<DocumentSnapshot>(
        stream: _db.collection('families').doc(widget.familyId).snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Text('دردشة العائلة');
          final data = snap.data!.data() as Map<String, dynamic>?;
          return Column(
            children: [
              Text(data?['name'] ?? 'دردشة العائلة',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const Text('الرسائل تُحذف تلقائياً عند الخروج 🛡️',
                  style: TextStyle(color: Colors.amber, fontSize: 9)),
            ],
          );
        },
      ),
      centerTitle: true,
      iconTheme: const IconThemeData(color: Colors.white),
      actions: [
        IconButton(
          icon: const Icon(Icons.notifications, color: Colors.amber),
          onPressed: () => _showPremiumFeatures(),
        ),
      ],
    );
  }

  Widget _buildRoomSelector() {
    return AppTheme.glassContainer(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _roomNames.entries.map((entry) {
            final isSelected = _selectedRoom == entry.key;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: ChoiceChip(
                label: Text(entry.value),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() => _selectedRoom = entry.key);
                },
                selectedColor: Colors.amber.withValues(alpha: 0.3),
                backgroundColor: Colors.white.withValues(alpha: 0.1),
                labelStyle: TextStyle(
                  color: isSelected ? Colors.amber : Colors.white70,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMessagesList(String myUid) {
    return StableStreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('families')
          .doc(widget.familyId)
          .collection('messages')
          .where('room', isEqualTo: _selectedRoom)
          .orderBy('timestamp', descending: false)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.all(15),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final msg = MessageModel.fromMap(data, docs[index].id);
            bool isMe = msg.senderId == myUid;

            return Dismissible(
              key: Key(msg.id),
              direction: DismissDirection.startToEnd,
              confirmDismiss: (dir) async {
                setState(() => _replyTo = msg);
                return false;
              },
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: const Icon(Icons.reply, color: Colors.amber),
              ),
              child: _buildMessageBubble(msg, data, isMe, docs[index].id),
            );
          },
        );
      },
    );
  }

  Widget _buildMessageBubble(MessageModel msg, Map<String, dynamic> data,
      bool isMe, String messageId) {
    final reactions = data['reactions'] as Map<String, dynamic>? ?? {};
    final reactionsList = reactions.values.toList();

    return Align(
      alignment: isMe ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        child: Row(
          mainAxisAlignment:
              isMe ? MainAxisAlignment.start : MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe)
              CircleAvatar(
                radius: 15,
                backgroundImage: (data['senderPic'] != null &&
                        data['senderPic'].toString().isNotEmpty &&
                        Uri.tryParse(data['senderPic'].toString())
                                ?.host
                                .isNotEmpty ==
                            true)
                    ? CachedNetworkImageProvider(data['senderPic'])
                    : null,
                child: (data['senderPic'] == null ||
                        data['senderPic'].toString().isEmpty ||
                        Uri.tryParse(data['senderPic'].toString())
                                ?.host
                                .isEmpty ==
                            true)
                    ? const Icon(Icons.person, size: 15)
                    : null,
              ),
            const SizedBox(width: 8),
            if (!isMe)
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz,
                    color: Colors.white38, size: 18),
                onSelected: (value) {
                  if (value == 'report') {
                    _reportFamilyMessage(messageId, data);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'report',
                    child: Text('إبلاغ عن الرسالة'),
                  ),
                ],
              ),
            Flexible(
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (!isMe)
                    Text(data['senderName'] ?? '',
                        style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white38,
                            fontWeight: FontWeight.bold)),
                  GestureDetector(
                    onLongPress: () => _showReactionPicker(messageId),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isMe
                            ? Colors.amber.withValues(alpha: 0.1)
                            : Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: isMe
                                ? Colors.amber.withValues(alpha: 0.3)
                                : Colors.white.withValues(alpha: 0.1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (data['replyTo'] != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                  color: Colors.black26,
                                  borderRadius: BorderRadius.circular(10)),
                              child: Text(data['replyTo']['text'],
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: Colors.white54)),
                            ),
                          if (data['type'] == 'post_share' &&
                              data['postId']?.toString().isNotEmpty == true)
                            _buildSharedPostCard(data, isMe)
                          else
                            Text(msg.text,
                                style: TextStyle(
                                    color: isMe ? Colors.amber : Colors.white,
                                    fontSize: 14)),
                          if (reactionsList.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 5,
                              children: reactionsList
                                  .map((emoji) => Text(emoji,
                                      style: const TextStyle(fontSize: 12)))
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSharedPostCard(Map<String, dynamic> data, bool isMe) {
    final imageUrl = data['postImage']?.toString() ?? '';
    final postId = data['postId'].toString();
    final author = data['postAuthorName']?.toString().isNotEmpty == true
        ? data['postAuthorName'].toString()
        : data['senderName']?.toString() ?? '';
    final content = data['postContent']?.toString() ?? data['text']?.toString() ?? '';

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SinglePostPage(postId: postId)),
      ),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: isMe ? Colors.amber.withValues(alpha: 0.12) : Colors.black26,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageUrl.isNotEmpty)
              SmartCachedImage(
                imageUrl: imageUrl,
                height: 130,
                width: double.infinity,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('منشور من $author',
                      style: const TextStyle(
                          color: Colors.amber,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                  if (content.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(content,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ],
                  const SizedBox(height: 6),
                  const Text('اضغط لفتح المنشور',
                      style: TextStyle(color: Colors.white54, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showReactionPicker(String messageId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1A050E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('اختر رد فعل',
                style: TextStyle(
                    color: Colors.amber,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            Wrap(
              spacing: 15,
              runSpacing: 15,
              children: ['❤️', '👍', '😂', '😮', '😢', '🔥'].map((emoji) {
                return GestureDetector(
                  onTap: () {
                    _addReaction(messageId, emoji);
                    Navigator.pop(context);
                  },
                  child: Text(emoji, style: const TextStyle(fontSize: 30)),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showPremiumFeatures() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A050E),
        title: const Text('الميزات المميزة 🍎',
            style: TextStyle(color: Colors.amber)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _premiumFeature('🎤', 'الدردشة الصوتية', 'مكالمة صوتية مع الأعضاء'),
            _premiumFeature('📁', 'مشاركة الملفات', 'مشاركة الصور والمستندات'),
            _premiumFeature('🔔', 'إشعارات متقدمة', 'تخصيص الإشعارات'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _premiumFeature(String icon, String title, String description) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Text(icon, style: const TextStyle(fontSize: 30)),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                Text(description,
                    style:
                        const TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.lock, color: Colors.amber),
        ],
      ),
    );
  }

  Widget _buildReplyPreview() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.black26,
      child: Row(
        children: [
          const Icon(Icons.reply, color: Colors.amber, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(_replyTo!.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white54))),
          IconButton(
              icon: const Icon(Icons.close, size: 18, color: Colors.white),
              onPressed: () => setState(() => _replyTo = null)),
        ],
      ),
    );
  }

  Widget _buildMessageInput(UserModel user) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
          color: Color(0xFF3D0B16),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton(
              icon: Icon(Icons.emoji_emotions_outlined,
                  color: _showEmojiPicker ? Colors.amber : Colors.white54),
              onPressed: () =>
                  setState(() => _showEmojiPicker = !_showEmojiPicker),
            ),
            Expanded(
              child: SocialAutocompleteField(
                controller: _messageController,
                maxLines: null,
                style: const TextStyle(color: Colors.white),
                onTap: () => setState(() => _showEmojiPicker = false),
                decoration: const InputDecoration(
                    hintText: 'اكتب رسالة للعائلة...',
                    hintStyle: TextStyle(color: Colors.white24),
                    border: InputBorder.none),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.send_rounded, color: Colors.amber),
              onPressed: () => _sendMessage(user),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmojiPicker() {
    return SafeArea(
      top: false,
      child: Container(
        height: 200,
        color: const Color(0xFF1A050E),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8, mainAxisSpacing: 10, crossAxisSpacing: 10),
          itemCount: _emojis.length,
          itemBuilder: (context, index) {
            return GestureDetector(
              onTap: () {
                _messageController.text += _emojis[index];
                _messageController.selection = TextSelection.fromPosition(
                    TextPosition(offset: _messageController.text.length));
              },
              child: Center(
                  child: Text(_emojis[index],
                      style: const TextStyle(fontSize: 24))),
            );
          },
        ),
      ),
    );
  }
}
