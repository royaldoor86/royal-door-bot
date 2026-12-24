import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../services/firestore_service.dart';
import '../../services/blocked_users_service.dart';
import '../../services/localization_service.dart';
import '../../models/chat_model.dart';
import '../../models/user_model.dart';
import '../../app_theme.dart';
import '../../theme/reusable_widgets.dart';
import 'individual_chat_page.dart';
import 'group_chat_page.dart';
import '../profile/user_details_view_page.dart';
import '../../services/facebook_friend_sync_service.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import '../../widgets/feature_lock_wrapper.dart';
import '../../widgets/royal_frame_widget.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});

  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage>
  with TickerProviderStateMixin {
  late TabController _tabController;
  late TabController _subTabController;
  late AnimationController _searchPulseController;
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _isSearching = false;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _subTabController = TabController(length: 3, vsync: this);
    _searchPulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
    
    _tabController.addListener(_handleMainTabChanged);
    _subTabController.addListener(_handleSubTabChanged);
    // تسخين كاش المحظورين حتى لا يتأخر أول بث بعد تنقل التبويبات
    BlockedUsersService.instance.ensureLoaded();
  }

  void _handleMainTabChanged() {
    if (!mounted) return;
    setState(() {
      _filter = 'all'; // إعادة تعيين الفلتر عند تغيير التبويب الرئيسي
      _subTabController.index = 0; // إعادة تعيين التبويب الفرعي
    });
  }

  void _handleSubTabChanged() {
    if (!mounted) return;
    setState(() {
      // تحديث الفلتر بناءً على التبويب الفرعي المحدد
      switch (_subTabController.index) {
        case 0:
          _filter = 'all';
          break;
        case 1:
          _filter = 'unread';
          break;
        case 2:
          _filter = 'groups';
          break;
      }
    });
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleMainTabChanged);
    _subTabController.removeListener(_handleSubTabChanged);
    _tabController.dispose();
    _subTabController.dispose();
    _searchDebounce?.cancel();
    _searchPulseController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    // البحث التلقائي من 4 خانات فأكثر فقط — حتى لا ينقلك
    // حرف واحد إلى ملف شخصي خاطئ أثناء الكتابة
    if (value.trim().length < 4) return;
    _searchDebounce = Timer(const Duration(milliseconds: 800), _searchAndShowProfile);
  }

  Future<void> _searchAndShowProfile() async {
    final royalId = _searchController.text.trim();
    // البحث اليدوي (زر/إدخال) يقبل أي طول — حتى آيدي من حرف واحد
    if (royalId.isEmpty || _isSearching) return;
    _searchDebounce?.cancel();
    setState(() => _isSearching = true);
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('يجب تسجيل الدخول أولاً')));
        }
        return;
      }
      final targetUser = await _firestoreService.getUserByRoyalId(royalId);
      if (!mounted) return;
      if (targetUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('لم يتم العثور على مستخدم بهذا الآيدي')));
        return;
      }
      if (await BlockedUsersService.instance
          .isBlockedEitherWay(targetUser.uid)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('لا يمكن فتح هذا الملف — يوجد حظر بينكما')));
        return;
      }
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => UserDetailsViewPage(user: targetUser)));
      _searchController.clear();
    } catch (e) {
      debugPrint('Search by Royal ID failed: $e');
      final msg = e.toString();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('خطأ البحث: ${msg.length > 120 ? msg.substring(0, 120) : msg}')));
      }
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trans = Translations.of(context);
    return FeatureLockWrapper(
      lockField: 'isChatLocked',
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text(trans.get('chats'),
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 20)),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.group_add_rounded,
                  color: AppTheme.royalGold, size: 28),
              onPressed: _showCreateGroupDialog,
            ),
            const SizedBox(width: 8),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: AppTheme.royalGold,
            labelColor: AppTheme.royalGold,
            unselectedLabelColor: Colors.white38,
            tabs: [
              Tab(text: trans.get('chats')),
              const Tab(text: 'Requests'),
              const Tab(text: 'الأصدقاء'),
              const Tab(text: 'Facebook'),
            ],
          ),
        ),
        body: AppTheme.background(
          child: Column(
            children: [
              _buildSearchBar(trans),
              if (_tabController.index == 0) _buildSubTabBar(),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _KeepAliveTab(child: _buildChatList()),
                    const _KeepAliveTab(child: _FriendRequestsList()),
                    const _KeepAliveTab(child: _FriendsList()),
                    const _KeepAliveTab(child: _FacebookFriendsTab()),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  void _showCreateGroupDialog() {
    showDialog(
      context: context,
      builder: (_) => const _CreateGroupDialog(),
    );
  }

  Widget _buildSubTabBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        border: Border(
          bottom: BorderSide(
            color: AppTheme.royalGold.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: TabBar(
        controller: _subTabController,
        indicatorColor: AppTheme.royalGold,
        labelColor: AppTheme.royalGold,
        unselectedLabelColor: Colors.white38,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(fontSize: 12),
        tabs: const [
          Tab(text: 'الكل'),
          Tab(text: 'غير مقروء'),
          Tab(text: 'المجموعات'),
        ],
      ),
    );
  }

  Widget _buildFilterChips(Translations trans) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _filterChip('All', 'all'),
          _filterChip('Unread', 'unread'),
          _filterChip('Groups', 'groups'),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    bool isSelected = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: Container(
        margin: const EdgeInsets.only(left: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.royalGold
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                color: isSelected ? Colors.black : Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildSearchBar(Translations trans) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: AnimatedBuilder(
        animation: _searchPulseController,
        builder: (context, child) {
          final pulse = _searchPulseController.value;
          final firstColor = Color.lerp(
              const Color(0xFFD4AF37), const Color(0xFF00D9FF), pulse)!;
          final secondColor = Color.lerp(
              const Color(0xFF7C3AED), const Color(0xFFFF4F9A), pulse)!;
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  firstColor.withValues(alpha: 0.28),
                  secondColor.withValues(alpha: 0.20),
                  const Color(0xFF0D1728),
                ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: firstColor.withValues(alpha: 0.72),
                width: 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: firstColor.withValues(alpha: 0.24 + pulse * 0.16),
                  blurRadius: 22 + pulse * 8,
                  spreadRadius: 1 + pulse,
                ),
                BoxShadow(
                  color: secondColor.withValues(alpha: 0.13),
                  blurRadius: 30,
                  offset: const Offset(-4, 6),
                ),
              ],
            ),
            child: AppTheme.glassContainer(
              opacity: 0.06,
              borderRadius: BorderRadius.circular(21),
              child: Row(
                children: [
                  const SizedBox(width: 15),
                  Transform.translate(
                    offset: Offset(0, -pulse * 1.5),
                    child: Icon(Icons.search_rounded,
                        color: firstColor, size: 25),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: 'ابحث بالآيدي الملكي...',
                        border: InputBorder.none,
                        hintStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 14),
                      ),
                      onChanged: _onSearchChanged,
                      onSubmitted: (_) => _searchAndShowProfile(),
                    ),
                  ),
                  if (_isSearching)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.royalGold,
                        ),
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: _searchAndShowProfile,
                      child: Container(
                        margin: const EdgeInsetsDirectional.only(end: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: firstColor.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: firstColor.withValues(alpha: 0.4)),
                        ),
                        child: Icon(Icons.search,
                            size: 16, color: firstColor),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildChatList() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StableStreamBuilder<List<ChatRoomModel>>(
      stream: BlockedUsersService.instance
          .filterChatRooms(_firestoreService.streamChatRooms(uid), uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton.icon(
              onPressed: () => setState(() {}),
              icon: const Icon(Icons.refresh, color: AppTheme.royalGold),
              label: const Text('إعادة تحميل المحادثات',
                  style: TextStyle(color: AppTheme.royalGold)),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const RoyalShimmerList(itemCount: 8, itemHeight: 70);
        }
        var rooms = snapshot.data!;

        if (_filter == 'unread') {
          rooms = rooms.where((r) => (r.unreadCounts[uid] ?? 0) > 0).toList();
        }
        if (_filter == 'groups') rooms = rooms.where((r) => r.isGroup).toList();

        return _ChatRoomsList(rooms: rooms, myUid: uid);
      },
    );
  }
}

class _CreateGroupDialog extends StatefulWidget {
  const _CreateGroupDialog();

  @override
  State<_CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<_CreateGroupDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final FirestoreService _firestoreService = FirestoreService();
  final ImagePicker _picker = ImagePicker();
  Uint8List? _groupImageBytes;
  XFile? _groupImageFile;
  String? _createdRoomId;
  final Set<String> _selectedMemberIds = {};
  bool _isSaving = false;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickGroupImage() async {
    final image = await _picker.pickImage(
        source: ImageSource.gallery, imageQuality: 70);
    if (image == null) return;
    final bytes = await image.readAsBytes();
    setState(() {
      _groupImageFile = image;
      _groupImageBytes = bytes;
    });
  }

  String _guessImageMimeType(XFile file) {
    final name = file.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.gif')) return 'image/gif';
    if (name.endsWith('.webp')) return 'image/webp';
    if (name.endsWith('.bmp')) return 'image/bmp';
    return 'image/jpeg';
  }

  Future<void> _createGroup() async {
    final name = _nameController.text.trim();
    final uid = _uid;
    if (name.isEmpty || uid.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      final roomId = _createdRoomId ?? await _firestoreService.createGroupChat(
        name: name,
        description: _descController.text.trim(),
        memberIds: _selectedMemberIds.toList(),
      );
      _createdRoomId = roomId;

      String? imageUrl;
      if (_groupImageBytes != null) {
        final parts = _groupImageFile?.name.split('.') ?? const <String>[];
        final extension = parts.length > 1
            ? parts.last.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')
            : 'jpg';
        final ref = FirebaseStorage.instance.ref().child(
            'group_pics/$roomId/cover_${DateTime.now().millisecondsSinceEpoch}.${extension.isEmpty ? 'jpg' : extension}');
        await ref.putData(
          _groupImageBytes!,
          SettableMetadata(contentType: _groupImageFile == null
              ? 'image/jpeg'
              : _guessImageMimeType(_groupImageFile!)),
        );
        imageUrl = await ref.getDownloadURL();
        await _firestoreService.updateGroupInfo(roomId, imageUrl: imageUrl);
      }

      if (mounted) {
        Navigator.pop(context);
        final participants = [uid, ..._selectedMemberIds];
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GroupChatPage(
              room: ChatRoomModel(
                id: roomId,
                participants: participants,
                isGroup: true,
                groupName: name,
                groupImage: imageUrl,
                groupDescription: _descController.text.trim(),
                admins: [uid],
                createdBy: uid,
                lastMessageTime: DateTime.now(),
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_createdRoomId != null
                ? 'تم إنشاء المجموعة، لكن تعذر رفع الصورة. اضغط إنشاء للمحاولة مجدداً'
                : 'تعذر إنشاء المجموعة أو رفع الصورة'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('إنشاء مجموعة 👥',
          style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // صورة المجموعة
              Center(
                child: GestureDetector(
                  onTap: _isSaving ? null : _pickGroupImage,
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: Colors.white10,
                    backgroundImage: _groupImageBytes != null
                        ? MemoryImage(_groupImageBytes!)
                        : null,
                    child: _groupImageBytes == null
                        ? const Icon(Icons.add_a_photo_rounded,
                            color: AppTheme.royalGold, size: 30)
                        : const Icon(Icons.edit_rounded,
                            color: Colors.white54, size: 20),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Center(
                child: Text('اضغط لإضافة صورة المجموعة',
                    style: TextStyle(color: Colors.white38, fontSize: 11)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _nameController,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'اسم المجموعة',
                  hintStyle: const TextStyle(color: Colors.white24),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descController,
                maxLines: 2,
                maxLength: 300,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'وصف المجموعة (اختياري)',
                  hintStyle: const TextStyle(color: Colors.white24),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              // اختيار الأعضاء
              const Text('الأعضاء',
                  style: TextStyle(
                      color: AppTheme.royalGold,
                      fontSize: 13,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              SizedBox(
                height: 160,
                child: StableStreamBuilder<List<UserModel>>(
                  stream: BlockedUsersService.instance
                      .filterUsers(_firestoreService.streamFriends(_uid)),
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(
                          child: CircularProgressIndicator(
                              color: AppTheme.royalGold));
                    }
                    final friends = snap.data!;
                    if (friends.isEmpty) {
                      return const Center(
                          child: Text('لا يوجد أصدقاء لإضافتهم',
                              style: TextStyle(color: Colors.white38)));
                    }
                    return ListView.builder(
                      itemCount: friends.length,
                      itemBuilder: (context, i) {
                        final f = friends[i];
                        final selected = _selectedMemberIds.contains(f.uid);
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: selected,
                          activeColor: AppTheme.royalGold,
                          title: Text(f.name,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13)),
                          secondary: CircleAvatar(
                            radius: 14,
                            backgroundColor: Colors.white10,
                            backgroundImage:
                                (f.profilePic.isNotEmpty &&
                                        Uri.tryParse(f.profilePic)
                                                ?.host
                                                .isNotEmpty ==
                                            true)
                                    ? CachedNetworkImageProvider(
                                        f.profilePic)
                                    : null,
                          ),
                          onChanged: _isSaving
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      _selectedMemberIds.add(f.uid);
                                    } else {
                                      _selectedMemberIds.remove(f.uid);
                                    }
                                  }),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.royalGold),
          onPressed: _isSaving ? null : _createGroup,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.black))
              : const Text('إنشاء',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}

/// يحمّل بيانات دفعة واحدة لمجموعة معرفات عبر [loader]، ويعيد الجلب
/// فقط عند تغيّر مجموعة المعرفات — بدل طلب شبكة منفصل لكل عنصر في القائمة.
class _IdBatchLoader<T> extends StatefulWidget {
  final List<String> ids;
  final Future<Map<String, T>> Function(List<String> ids) loader;
  final Widget Function(
      BuildContext context, Map<String, T> data, bool loading) builder;

  const _IdBatchLoader({
    required this.ids,
    required this.loader,
    required this.builder,
  });

  @override
  State<_IdBatchLoader<T>> createState() => _IdBatchLoaderState<T>();
}

class _IdBatchLoaderState<T> extends State<_IdBatchLoader<T>> {
  Map<String, T> _data = const {};
  bool _loading = false;
  String _key = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_IdBatchLoader<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    final ids = widget.ids
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final key = ids.join(',');
    if (key == _key) return;
    _key = key;
    if (ids.isEmpty) {
      setState(() {
        _data = const {};
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    widget.loader(ids).then((data) {
      if (!mounted || _key != key) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    }).catchError((_) {
      if (!mounted || _key != key) return;
      setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _data, _loading);
}

/// قائمة المحادثات مع جلب ملفات المشاركين دفعة واحدة.
/// سابقاً كانت كل بطاقة تستدعي Cloud Function بمفردها، فتكلفة فتح
/// الصفحة كانت=request واحد لكل محادثة — مع 20 محادثة يتأخر العرض ثواني.
class _ChatRoomsList extends StatelessWidget {
  final List<ChatRoomModel> rooms;
  final String myUid;

  const _ChatRoomsList({required this.rooms, required this.myUid});

  List<String> _participantUids() {
    final ids = <String>{};
    for (final room in rooms) {
      if (room.isGroup) continue;
      for (final id in room.participants) {
        if (id.isNotEmpty && id != myUid) ids.add(id);
      }
    }
    return ids.toList();
  }

  String _otherUid(ChatRoomModel room) {
    for (final id in room.participants) {
      if (id != myUid) return id;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final fs = FirestoreService();
    return _IdBatchLoader<UserModel>(
      ids: _participantUids(),
      loader: fs.getPublicUserProfiles,
      builder: (context, profiles, loading) {
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 10),
          itemCount: rooms.length,
          itemBuilder: (context, index) {
            final room = rooms[index];
            if (room.isGroup) {
              return _ChatTile(room: room, myUid: myUid);
            }
            final user = profiles[_otherUid(room)];
            if (user == null && loading) {
              return const SizedBox.shrink();
            }
            return _ChatTile(room: room, myUid: myUid, user: user);
          },
        );
      },
    );
  }
}

class _ChatTile extends StatelessWidget {
  final ChatRoomModel room;
  final String myUid;
  final UserModel? user;
  const _ChatTile({required this.room, required this.myUid, this.user});

  void _showDeleteConfirmation(
      BuildContext context, FirestoreService fs) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: const Text('حذف المحادثة',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
            'سيتم حذف المحادثة من قائمتك فقط، يمكنك بدء المحادثة مرة أخرى لاحقاً.',
            style: TextStyle(color: Colors.white70, fontSize: 14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await fs.deleteConversation(room.id, myUid);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('تم حذف المحادثة.'), backgroundColor: Colors.green),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final FirestoreService fs = FirestoreService();

    if (room.isGroup) {
      return _buildGroupTile(context, fs);
    }

    final user = this.user;
    if (user == null) return const SizedBox.shrink();
    {
        int unread = room.unreadCounts[myUid] ?? 0;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF102A43), Color(0xFF211A3A)],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.royalGold.withValues(alpha: 0.18)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.royalGold.withValues(alpha: 0.10),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: AppTheme.glassContainer(
              opacity: 0.04,
              borderGlow: true,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                contentPadding:
                  const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => IndividualChatPage(
                            otherUser: user, roomId: room.id))),
                onLongPress: () => _showDeleteConfirmation(context, fs),
                leading: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    RoyalFrameWidget(
                      frameUrl: user.currentFrame,
                      size: 56,
                      child: CircleAvatar(
                        radius: 26,
                          backgroundImage: (user.profilePic.isNotEmpty &&
                                  Uri.tryParse(user.profilePic)
                                          ?.host
                                          .isNotEmpty ==
                                      true)
                              ? CachedNetworkImageProvider(user.profilePic)
                              : null),
                    ),
                    if (user.showOnlineStatus && user.isCurrentlyOnline)
                      Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.black, width: 2.5))),
                  ],
                ),
                title: Text(user.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                subtitle: Text(room.lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: unread > 0 ? Colors.white70 : Colors.white38,
                        fontSize: 12)),
                trailing: _buildTrailing(room),
                ),
              ),
            ),
          ),
        );
    }
  }

  Widget _buildGroupTile(BuildContext context, FirestoreService fs) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF33251A), Color(0xFF102A43)],
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.royalGold.withValues(alpha: 0.22)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.royalGold.withValues(alpha: 0.12),
              blurRadius: 18,
              spreadRadius: 1,
            ),
          ],
        ),
        child: AppTheme.glassContainer(
          opacity: 0.04,
          borderGlow: true,
          child: Material(
            color: Colors.transparent,
            child: ListTile(
            contentPadding:
              const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => GroupChatPage(room: room))),
            onLongPress: () => _showDeleteConfirmation(context, fs),
            leading: CircleAvatar(
              radius: 26,
              backgroundColor: Colors.white10,
              backgroundImage: (room.groupImage != null &&
                      room.groupImage!.isNotEmpty &&
                      Uri.tryParse(room.groupImage!)?.host.isNotEmpty == true)
                  ? CachedNetworkImageProvider(room.groupImage!)
                  : null,
              child: (room.groupImage == null || room.groupImage!.isEmpty)
                  ? const Icon(Icons.groups, color: AppTheme.royalGold)
                  : null,
            ),
            title: Text(room.groupName ?? 'Group',
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14)),
            subtitle: Text(room.lastMessage,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white38, fontSize: 12)),
            trailing: _buildTrailing(room),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrailing(ChatRoomModel room) {
    final unread = room.unreadCounts[myUid] ?? 0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (room.mutedBy[myUid] == true)
          const Padding(
            padding: EdgeInsets.only(bottom: 2),
            child: Icon(Icons.notifications_off,
                size: 12, color: Colors.white24),
          ),
        Text(intl.DateFormat('hh:mm a').format(room.lastMessageTime),
            style: const TextStyle(color: Colors.white24, fontSize: 10)),
        if (unread > 0) ...[
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.royalGold,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              unread > 99 ? '99+' : '$unread',
              style: const TextStyle(
                  color: Colors.black,
                  fontSize: 10,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ],
    );
  }
}

class _FriendRequestsList extends StatelessWidget {
  const _FriendRequestsList();
  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final fs = FirestoreService();
    return StableStreamBuilder<List<Map<String, dynamic>>>(
      stream: fs.streamFriendRequests(uid),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const RoyalShimmerList(itemCount: 8, itemHeight: 70);
        }
        final reqs = snapshot.data!;
        if (reqs.isEmpty) {
          return const Center(
              child: Text('No friend requests',
                  style: TextStyle(color: Colors.white24)));
        }

        final senderIds = reqs
            .map((r) => r['senderId']?.toString() ?? '')
            .toList();
        return _IdBatchLoader<UserModel>(
          ids: senderIds,
          loader: fs.getPublicUserProfiles,
          builder: (context, profiles, loading) {
            return ListView.builder(
              itemCount: reqs.length,
              itemBuilder: (context, i) {
                final r = reqs[i];
                final sender = profiles[r['senderId']?.toString() ?? ''];
                if (sender == null) return const SizedBox.shrink();
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  child: AppTheme.glassContainer(
                    opacity: 0.05,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      child: ListTile(
                      leading: CircleAvatar(
                          backgroundImage: (sender.profilePic.isNotEmpty &&
                                  Uri.tryParse(sender.profilePic)
                                          ?.host
                                          .isNotEmpty ==
                                      true)
                              ? CachedNetworkImageProvider(sender.profilePic)
                              : null),
                      title: Text(sender.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                              icon: const Icon(Icons.check_circle,
                                  color: Colors.green),
                              constraints: const BoxConstraints(
                                  minWidth: 36, minHeight: 36),
                              padding: const EdgeInsets.all(6),
                              iconSize: 18,
                              visualDensity: VisualDensity.compact,
                              splashRadius: 18,
                              onPressed: () async {
                                try {
                                  await fs.acceptFriendRequest(
                                      r['id'], sender.uid, uid);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      const SnackBar(
                                          content: Text('تم قبول طلب الصداقة ✅'),
                                          backgroundColor: Colors.green),
                                    );
                                  }
                                } catch (e) {
                                  debugPrint('Error accepting friend request: $e');
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      const SnackBar(
                                          content: Text('حدث خطأ أثناء قبول طلب الصداقة'),
                                          backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              }),
                          IconButton(
                              icon: const Icon(Icons.cancel,
                                  color: Colors.redAccent),
                              constraints: const BoxConstraints(
                                  minWidth: 36, minHeight: 36),
                              padding: const EdgeInsets.all(6),
                              iconSize: 18,
                              visualDensity: VisualDensity.compact,
                              splashRadius: 18,
                              onPressed: () async {
                                try {
                                  await fs.rejectFriendRequest(r['id']);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      const SnackBar(
                                          content: Text('تم رفض طلب الصداقة'),
                                          backgroundColor: Colors.orange),
                                    );
                                  }
                                } catch (e) {
                                  debugPrint('Error rejecting friend request: $e');
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      const SnackBar(
                                          content: Text('حدث خطأ أثناء رفض طلب الصداقة'),
                                          backgroundColor: Colors.red),
                                    );
                                  }
                                }
                              }),
                        ],
                      ),
                      ),
                    ),
                  ),
                );
              },
            );
          }
        );
      },
    );
  }
}

class _FriendsList extends StatefulWidget {
  const _FriendsList();

  @override
  State<_FriendsList> createState() => _FriendsListState();
}

class _FriendsListState extends State<_FriendsList> with SingleTickerProviderStateMixin {
  late TabController _friendsTabController;
  String _friendsFilter = 'all';

  @override
  void initState() {
    super.initState();
    _friendsTabController = TabController(length: 3, vsync: this);

    _friendsTabController.addListener(_handleFriendsTabChanged);
  }

  void _handleFriendsTabChanged() {
    if (!mounted) return;
      setState(() {
        // تحديث الفلتر بناءً على التبويب الفرعي المحدد
        switch (_friendsTabController.index) {
          case 0:
            _friendsFilter = 'all';
            break;
          case 1:
            _friendsFilter = 'unread';
            break;
          case 2:
            _friendsFilter = 'groups';
            break;
        }
      });
  }

  @override
  void dispose() {
    _friendsTabController.removeListener(_handleFriendsTabChanged);
    _friendsTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final firestoreService = FirestoreService();
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Center(
          child:
              Text('يرجى تسجيل الدخول', style: TextStyle(color: Colors.white)));
    }

    return StableStreamBuilder<UserModel>(
      stream: firestoreService.streamUserData(user.uid),
      builder: (context, snapshot) {
        final userData = snapshot.data;

        return Column(
          children: [
            _buildFriendsSubTabBar(),
            Expanded(
              child: TabBarView(
                controller: _friendsTabController,
                children: [
                  _UserListStream(
                    stream: BlockedUsersService.instance.filterUsers(
                        firestoreService.streamFriends(user.uid)),
                    emptyMessage: 'لا يوجد أصدقاء حالياً',
                    filter: _friendsFilter,
                  ),
                  _UserListStream(
                    stream: BlockedUsersService.instance.filterUsers(
                        firestoreService
                            .streamUsersFromList(userData?.following ?? [])),
                    emptyMessage: 'لم تقم بمتابعة أحد بعد',
                    filter: _friendsFilter,
                  ),
                  _UserListStream(
                    stream: BlockedUsersService.instance.filterUsers(
                        firestoreService
                            .streamUsersFromList(userData?.followers ?? [])),
                    emptyMessage: 'لا يوجد معجبون حالياً',
                    filter: _friendsFilter,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFriendsSubTabBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        border: Border(
          bottom: BorderSide(
            color: AppTheme.royalGold.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: TabBar(
        controller: _friendsTabController,
        indicatorColor: AppTheme.royalGold,
        labelColor: AppTheme.royalGold,
        unselectedLabelColor: Colors.white38,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(fontSize: 12),
        tabs: const [
          Tab(text: 'الكل'),
          Tab(text: 'غير مقروء'),
          Tab(text: 'المجموعات'),
        ],
      ),
    );
  }
}

class _FacebookFriendsTab extends StatefulWidget {
  const _FacebookFriendsTab();

  @override
  State<_FacebookFriendsTab> createState() => _FacebookFriendsTabState();
}

class _FacebookFriendsTabState extends State<_FacebookFriendsTab> with SingleTickerProviderStateMixin {
  late TabController _facebookTabController;
  String _filter = 'all';
  User? _currentUser;

  @override
  void initState() {
    super.initState();
    _facebookTabController = TabController(length: 3, vsync: this);
    _currentUser = FirebaseAuth.instance.currentUser;

    _facebookTabController.addListener(_handleFacebookTabChanged);
  }

  void _handleFacebookTabChanged() {
    if (!mounted) return;
      setState(() {
        // تحديث الفلتر بناءً على التبويب الفرعي المحدد
        switch (_facebookTabController.index) {
          case 0:
            _filter = 'all';
            break;
          case 1:
            _filter = 'unread';
            break;
          case 2:
            _filter = 'groups';
            break;
        }
      });
  }

  @override
  void dispose() {
    _facebookTabController.removeListener(_handleFacebookTabChanged);
    _facebookTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Center(
          child:
              Text('يرجى تسجيل الدخول', style: TextStyle(color: Colors.white)));
    }

    return StableStreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final facebookLinked = (data?['facebookLinked'] as bool?) ?? false;
        final friendIds = (data?['facebookFriendIds'] as List?)
                ?.whereType<String>()
                .toList() ??
            <String>[];
        final facebookFriends = (data?['facebookFriendsData'] as List?)
                ?.whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList() ??
            <Map<String, dynamic>>[];

        return Column(
          children: [
            _buildFacebookSubTabBar(),
            Expanded(
              child: _buildFacebookContent(facebookLinked, friendIds, facebookFriends),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFacebookSubTabBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        border: Border(
          bottom: BorderSide(
            color: AppTheme.royalGold.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: TabBar(
        controller: _facebookTabController,
        indicatorColor: AppTheme.royalGold,
        labelColor: AppTheme.royalGold,
        unselectedLabelColor: Colors.white38,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(fontSize: 12),
        tabs: const [
          Tab(text: 'الكل'),
          Tab(text: 'غير مقروء'),
          Tab(text: 'المجموعات'),
        ],
      ),
    );
  }

  Widget _buildFacebookContent(bool facebookLinked, List<String> friendIds, List<Map<String, dynamic>> facebookFriends) {
    return TabBarView(
      controller: _facebookTabController,
      children: [
        _buildFacebookFriendsList(facebookLinked, friendIds, facebookFriends, 'all'),
        _buildFacebookFriendsList(facebookLinked, friendIds, facebookFriends, 'unread'),
        _buildFacebookFriendsList(facebookLinked, friendIds, facebookFriends, 'groups'),
      ],
    );
  }

  Widget _buildFacebookFriendsList(bool facebookLinked, List<String> friendIds, List<Map<String, dynamic>> facebookFriends, String filter) {
    // Apply filtering logic based on the filter parameter
    List<Map<String, dynamic>> filteredFriends = facebookFriends;
    
    if (filter == 'unread') {
      // Filter friends with unread messages (if you have unread tracking for Facebook friends)
      // For now, this would be empty since we don't track unread for Facebook friends
      filteredFriends = [];
    } else if (filter == 'groups') {
      // Filter for Facebook groups (if applicable)
      // For now, this would be empty since we don't have Facebook groups
      filteredFriends = [];
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!facebookLinked)
              SingleChildScrollView(
                child: Card(
                  color: Colors.white.withValues(alpha: 0.08),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Icon(Icons.facebook,
                            color: AppTheme.royalGold, size: 36),
                        const SizedBox(height: 12),
                        const Text(
                          'ربط حساب فيسبوك يسمح لك بعرض أصدقاءك داخل المحادثات وإرسال طلبات صداقة مباشرة.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: () async {
                            await _connectFacebookAndSync(context);
                          },
                          icon: const Icon(Icons.link),
                          label: const Text('ربط ومزامنة فيسبوك'),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.royalGold),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.greenAccent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تم ربط فيسبوك ومزامنة ${friendIds.length} صديقًا.',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await FacebookFriendSyncService.clearFacebookSync();
                      await FacebookAuth.instance.logOut();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم حذف ربط فيسبوك')),
                        );
                      }
                    },
                    icon: const Icon(Icons.link_off, color: Colors.redAccent),
                    label: const Text('إلغاء الربط',
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('الكل'),
                    selected: _filter == 'all',
                    selectedColor: AppTheme.royalGold.withValues(alpha: 0.2),
                    checkmarkColor: AppTheme.royalGold,
                    labelStyle: TextStyle(
                      color: _filter == 'all' ? Colors.white : Colors.white70,
                    ),
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                  FilterChip(
                    label: const Text('مسجلون'),
                    selected: _filter == 'registered',
                    selectedColor: AppTheme.royalGold.withValues(alpha: 0.2),
                    checkmarkColor: AppTheme.royalGold,
                    labelStyle: TextStyle(
                      color: _filter == 'registered'
                          ? Colors.white
                          : Colors.white70,
                    ),
                    onSelected: (_) => setState(() => _filter = 'registered'),
                  ),
                  FilterChip(
                    label: const Text('غير مسجلين'),
                    selected: _filter == 'unregistered',
                    selectedColor: AppTheme.royalGold.withValues(alpha: 0.2),
                    checkmarkColor: AppTheme.royalGold,
                    labelStyle: TextStyle(
                      color: _filter == 'unregistered'
                          ? Colors.white
                          : Colors.white70,
                    ),
                    onSelected: (_) =>
                        setState(() => _filter = 'unregistered'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 360,
                child: friendIds.isEmpty && facebookFriends.isEmpty
                    ? const Center(
                        child: Text('لا يوجد أصدقاء متاحون حاليًا من فيسبوك',
                            style: TextStyle(color: Colors.white24)))
                    : FutureBuilder<List<Map<String, dynamic>>>(
                        future: FacebookFriendSyncService
                            .getRegisteredFacebookFriendsInApp(friendIds),
                        builder: (context, userSnapshot) {
                          if (!userSnapshot.hasData) {
                            return const Center(
                                child: CircularProgressIndicator(
                                    color: AppTheme.royalGold));
                          }

                          final registeredUsers =
                              <String, Map<String, dynamic>>{};
                          for (final appUser in userSnapshot.data ?? []) {
                            final facebookId =
                                appUser['facebookId']?.toString();
                            if (facebookId != null && facebookId.isNotEmpty) {
                              registeredUsers[facebookId] = appUser;
                            }
                          }

                          final displayItems = facebookFriends.isEmpty
                              ? (userSnapshot.data ?? [])
                                  .whereType<Map<String, dynamic>>()
                                  .map((appUser) => {
                                        'facebookId': appUser['facebookId']
                                                ?.toString() ??
                                            '',
                                        'name': appUser['name']?.toString() ??
                                            'Facebook Friend',
                                        'pictureUrl': '',
                                        'appUser': appUser,
                                      })
                                  .toList()
                              : facebookFriends.map((friend) {
                                  final facebookId =
                                      friend['facebookId']?.toString() ?? '';
                                  final appUser = registeredUsers[facebookId];
                                  return {
                                    'facebookId': facebookId,
                                    'name': friend['name']?.toString() ??
                                        'Facebook Friend',
                                    'pictureUrl':
                                        friend['pictureUrl']?.toString() ??
                                            '',
                                    'appUser': appUser,
                                  };
                                }).toList();

                          final filteredItems = displayItems.where((item) {
                            final appUserMap =
                                item['appUser'] as Map<String, dynamic>?;
                            final appUid =
                                appUserMap?['uid']?.toString() ?? '';
                            if (appUid.isNotEmpty &&
                                BlockedUsersService.instance
                                    .isBlockedByMe(appUid)) {
                              return false;
                            }
                            final hasAppAccount = appUserMap != null;
                            switch (_filter) {
                              case 'registered':
                                return hasAppAccount;
                              case 'unregistered':
                                return !hasAppAccount;
                              default:
                                return true;
                            }
                          }).toList();

                          if (filteredItems.isEmpty) {
                            return const Center(
                                child: Text(
                                    'لا توجد عناصر تطابق هذا الفلتر حالياً',
                                    style: TextStyle(color: Colors.white24)));
                          }

                          final appUids = filteredItems
                              .map((item) =>
                                  (item['appUser']
                                          as Map<String, dynamic>?)?['uid']
                                      ?.toString() ??
                                  '')
                              .where((id) => id.isNotEmpty)
                              .toList();
                          return _IdBatchLoader<Map<String, dynamic>>(
                            ids: appUids,
                            loader: (ids) => FirestoreService()
                                .getFriendshipStatesBatch(
                                    _currentUser!.uid, ids),
                            builder: (context, states, statesLoading) {
                          return ListView.separated(
                            itemCount: filteredItems.length,
                            separatorBuilder: (_, __) => const Divider(
                                color: Colors.white10, height: 20),
                            itemBuilder: (context, index) {
                              final item = filteredItems[index];
                              final appUser =
                                  item['appUser'] as Map<String, dynamic>?;
                              final friendName = item['name']?.toString() ??
                                  'Facebook Friend';
                              final friendPicture =
                                  item['pictureUrl']?.toString() ?? '';
                              final friendId =
                                  item['facebookId']?.toString() ?? '';

                              if (appUser == null) {
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: Colors.white10,
                                    backgroundImage: friendPicture.isNotEmpty
                                        ? CachedNetworkImageProvider(
                                            friendPicture)
                                        : null,
                                    child: friendPicture.isEmpty
                                        ? Text(friendName.isNotEmpty
                                            ? friendName[0].toUpperCase()
                                            : 'F')
                                        : null,
                                  ),
                                  title: Text(friendName,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold)),
                                  subtitle: const Text(
                                      'ليس لديه حساب في التطبيق بعد',
                                      style:
                                          TextStyle(color: Colors.white38)),
                                  trailing: TextButton.icon(
                                    onPressed: () async {
                                      await _shareAppInvite(
                                          context, friendName);
                                    },
                                    icon: const Icon(Icons.share,
                                        color: AppTheme.royalGold),
                                    label: const Text('دعوة',
                                        style: TextStyle(
                                            color: AppTheme.royalGold)),
                                  ),
                                );
                              }

                              final friend = UserModel.fromMap(
                                Map<String, dynamic>.from(appUser),
                                appUser['uid']?.toString() ?? '',
                              );
                              final stateData = states[friend.uid];
                              final state = stateData?['status'] ?? 'none';
                              final requestId =
                                  stateData?['requestId']?.toString();
                              return ListTile(
                                    leading: RoyalFrameWidget(
                                      frameUrl: friend.currentFrame,
                                      size: 44,
                                      child: CircleAvatar(
                                        backgroundColor: Colors.white10,
                                        backgroundImage:
                                            friend.profilePic.isNotEmpty
                                                ? CachedNetworkImageProvider(
                                                    friend.profilePic)
                                                : null,
                                        child: friend.profilePic.isEmpty
                                            ? const Icon(Icons.person)
                                            : null,
                                      ),
                                    ),
                                    title: Text(friend.name,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold)),
                                    subtitle: Text(friend.royalId,
                                        style: const TextStyle(
                                            color: Colors.white38)),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (state == 'friends')
                                          TextButton.icon(
                                            onPressed: () async {
                                              final roomId =
                                                  await FirestoreService()
                                                      .ensureChatRoomExists(
                                                          _currentUser!.uid,
                                                          friend.uid);
                                              if (!context.mounted) return;
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      IndividualChatPage(
                                                    otherUser: friend,
                                                    roomId: roomId,
                                                  ),
                                                ),
                                              );
                                            },
                                            icon: const Icon(Icons.chat,
                                                color: AppTheme.royalGold),
                                            label: const Text('دردشة',
                                                style: TextStyle(
                                                    color:
                                                        AppTheme.royalGold)),
                                          )
                                        else if (state == 'pending')
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Chip(
                                                label: Text('طلب مرسل',
                                                    style: TextStyle(
                                                        fontSize: 12)),
                                                backgroundColor:
                                                    Colors.orangeAccent,
                                              ),
                                              const SizedBox(width: 6),
                                              TextButton.icon(
                                                onPressed: () async {
                                                  try {
                                                    if (requestId == null ||
                                                        requestId.isEmpty) {
                                                      if (context.mounted) {
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(
                                                          const SnackBar(
                                                            content: Text('معرف الطلب غير صالح'),
                                                            backgroundColor: Colors.red),
                                                        );
                                                      }
                                                      return;
                                                    }

                                                    await FirestoreService()
                                                        .cancelFriendRequest(
                                                            requestId);
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(
                                                              context)
                                                          .showSnackBar(
                                                        SnackBar(
                                                            content: Text(
                                                                'تم إلغاء طلب الصداقة إلى ${friend.name}'),
                                                            backgroundColor: Colors.orange),
                                                      );
                                                    }
                                                  } catch (e) {
                                                    debugPrint('Error canceling friend request: $e');
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(
                                                              context)
                                                          .showSnackBar(
                                                        const SnackBar(
                                                          content: Text('حدث خطأ أثناء إلغاء طلب الصداقة'),
                                                          backgroundColor: Colors.red),
                                                      );
                                                    }
                                                  }
                                                },
                                                icon: const Icon(Icons.undo,
                                                    color: Colors.redAccent),
                                                label: const Text('إلغاء',
                                                    style: TextStyle(
                                                        color: Colors
                                                            .redAccent)),
                                              ),
                                            ],
                                          )
                                        else if (state == 'incoming')
                                          TextButton.icon(
                                            onPressed: () async {
                                              try {
                                                if (requestId == null || requestId.isEmpty) {
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(context)
                                                        .showSnackBar(
                                                      const SnackBar(
                                                        content: Text('معرف الطلب غير صالح'),
                                                        backgroundColor: Colors.red),
                                                      );
                                                  }
                                                  return;
                                                }

                                                await FirestoreService()
                                                    .acceptFriendRequest(
                                                  requestId,
                                                  friend.uid,
                                                  _currentUser!.uid,
                                                );
                                                
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                          'تمت إضافة ${friend.name} إلى قائمة الأصدقاء ✅'),
                                                      backgroundColor: Colors.green),
                                                  );
                                                }
                                              } catch (e) {
                                                debugPrint('Error accepting friend request: $e');
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text('حدث خطأ أثناء قبول طلب الصداقة: $e'),
                                                      backgroundColor: Colors.red),
                                                  );
                                                }
                                              }
                                            },
                                            icon: const Icon(
                                                  Icons.check_circle,
                                                  color: Colors.greenAccent),
                                            label: const Text('قبول',
                                                  style: TextStyle(
                                                      color:
                                                          Colors.greenAccent)),
                                          )
                                        else
                                          TextButton.icon(
                                            onPressed: () async {
                                              try {
                                                if (_currentUser!.uid == friend.uid) {
                                                  return;
                                                }
                                                await FirestoreService()
                                                    .sendFriendRequest(
                                                        _currentUser!.uid, friend.uid);
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                          'تم إرسال طلب صداقة إلى ${friend.name} ✅'),
                                                      backgroundColor: Colors.green),
                                                  );
                                                }
                                              } catch (e) {
                                                debugPrint('Error sending friend request: $e');
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    const SnackBar(
                                                      content: Text('حدث خطأ أثناء إرسال طلب الصداقة'),
                                                      backgroundColor: Colors.red),
                                                    );
                                                }
                                              }
                                            },
                                            icon: const Icon(
                                                Icons.person_add_alt_1,
                                                color: AppTheme.royalGold),
                                            label: const Text('إضافة',
                                                style: TextStyle(
                                                    color:
                                                        AppTheme.royalGold)),
                                          ),
                                      ],
                                    ),
                                  );
                            },
                          );
                        }
                      );
                    }
                    ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> _shareAppInvite(BuildContext context, String friendName) async {
  final currentUser = FirebaseAuth.instance.currentUser;
  final inviterName = currentUser?.displayName ?? currentUser?.email ?? 'صديق';
  final message =
      'أدعوك للانضمام إلى تطبيق رويال دور $inviterName\nhttps://royaldoor.app';

  await Share.share(message, subject: 'دعوة إلى رويال دور');

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم إرسال دعوة إلى $friendName')),
    );
  }
}

Future<void> _connectFacebookAndSync(BuildContext context) async {
  try {
    debugPrint('بدء ربط فيسبوك...');
    final result = await FacebookAuth.instance.login(
      permissions: const ['public_profile', 'email', 'user_friends'],
    );

    debugPrint('نتيجة تسجيل الدخول: ${result.status}');
    if (result.status != LoginStatus.success || result.accessToken == null) {
      debugPrint('فشل تسجيل الدخول: ${result.status}');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إلغاء ربط فيسبوك أو فشل الإذن')),
        );
      }
      return;
    }

    debugPrint('بدء مزامنة الأصدقاء...');
    await FacebookFriendSyncService.syncFacebookFriendsToApp(
        result.accessToken!.token);
    debugPrint('تمت المزامنة بنجاح');

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم ربط ومزامنة أصدقاء فيسبوك بنجاح')),
      );
    }
  } catch (e) {
    debugPrint('خطأ في ربط فيسبوك: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل ربط فيسبوك: $e')),
      );
    }
  }
}

class _UserListStream extends StatelessWidget {
  final Stream<List<UserModel>> stream;
  final String emptyMessage;
  final String filter;

  const _UserListStream({
    required this.stream,
    required this.emptyMessage,
    this.filter = 'all',
  });

  @override
  Widget build(BuildContext context) {
    return StableStreamBuilder<List<UserModel>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: AppTheme.royalGold));
        }

        final users = snapshot.data ?? [];
        
        // Apply filtering based on the filter parameter
        List<UserModel> filteredUsers = users;
        if (filter == 'unread') {
          // Filter users with unread messages (would need unread tracking implementation)
          // For now, show all users since we don't have unread tracking for friends list
          filteredUsers = users;
        } else if (filter == 'groups') {
          // Filter for groups only - friends list doesn't have groups
          filteredUsers = [];
        }

        if (filteredUsers.isEmpty) {
          return Center(
              child: Text(emptyMessage,
                  style: const TextStyle(color: Colors.white24)));
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: filteredUsers.length,
          separatorBuilder: (context, index) =>
              const Divider(color: Colors.white10, height: 20),
          itemBuilder: (context, index) {
            final user = filteredUsers[index];
            return ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              leading: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: AppTheme.royalGold.withValues(alpha: 0.3),
                      width: 1.5),
                ),
                child: RoyalFrameWidget(
                  frameUrl: user.currentFrame,
                  size: 60,
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: Colors.white10,
                    backgroundImage: user.profilePic.isNotEmpty
                        ? CachedNetworkImageProvider(user.profilePic)
                        : null,
                    child: user.profilePic.isEmpty
                        ? const Icon(Icons.person, color: Colors.white38)
                        : null,
                  ),
                ),
              ),
              title: Text(user.name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
              trailing: const Icon(Icons.arrow_forward_ios,
                  size: 14, color: Colors.white24),
              onTap: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => UserDetailsViewPage(user: user)));
              },
            );
          },
        );
      },
    );
  }
}

/// يحافظ على بقاء محتوى التبويب حيّاً عند التنقل بين تبويبات
/// TabBarView — بدونه تُدمَّر القائمة وتُعاد من الصفر عند كل عودة
/// (ومضة تحميل واختفاء مؤقت للمحادثات).
class _KeepAliveTab extends StatefulWidget {
  final Widget child;
  const _KeepAliveTab({required this.child});

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
