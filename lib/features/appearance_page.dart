import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:lottie/lottie.dart';
import '../services/firestore_service.dart';
import '../models/user_model.dart';
import '../widgets/animated_vehicle_preview.dart';
import '../widgets/royal_frame_widget.dart';
import '../ui/widgets/royal_animated_frame.dart';
import '../widgets/mic_frame_widget.dart';
import '../data/royal_voice_catalog.dart';
import '../services/royal_privilege_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class AppearancePage extends StatefulWidget {
  const AppearancePage({super.key});

  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirestoreService _firestoreService = FirestoreService();

  String? _previewFrame;
  String? _previewBadge;
  String? _previewTitleId;
  String? _previewTitleName;
  String? _previewTitleImageUrl;
  String? _previewEntryEffect;
  Map<String, String>? _previewVehicle;
  String? _previewItemType;
  Map<String, dynamic>? _previewItemData;
  String? _previewMicFrame;
  String? _previewBubble;
  String? _previewSeat;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 12, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _applyAppearance() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    Map<String, dynamic> updates = {};
    if (_previewFrame != null) updates['currentFrame'] = _previewFrame;
    if (_previewBadge != null) updates['activeBadge'] = _previewBadge;
    if (_previewTitleId != null) {
      updates['activeTitleId'] = _previewTitleId;
      updates['activeTitleName'] = _previewTitleName ?? '';
      updates['activeTitleImageUrl'] = _previewTitleImageUrl ?? '';
    }
    if (_previewEntryEffect != null) {
      updates['entryEffect'] = _previewEntryEffect;
    }

    if (_previewVehicle != null) {
      updates['activeVehicleUrl'] = _previewVehicle!['url'];
      updates['activeVehicleType'] = _previewVehicle!['type'];
    }
    if (_previewMicFrame != null) {
      updates['currentMicFrame'] = _previewMicFrame;
      final accent = micFrameAccentFor(_previewMicFrame);
      if (accent != null) {
        updates['micAccentColor'] = accent.toARGB32().toRadixString(16);
      }
    }
    if (_previewBubble != null) updates['chatBubble'] = _previewBubble;
    if (_previewSeat != null) updates['currentRoyalSeat'] = _previewSeat;
    if (_previewItemData != null &&
        const {
          'elite_frame',
          'military_frame',
          'animated_profile',
          'profile_deco'
        }.contains(_previewItemType)) {
      final field = _gifFieldFor(_previewItemType!);
      if (field.isNotEmpty) {
        updates[field] = (_previewItemData!['itemKey'] ?? '').toString();
      }
    }

    if (updates.isNotEmpty) {
      try {
        await _db.collection('users').doc(user.uid).update(updates);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تفعيل المظهر الملكي الجديد بنجاح! 👑✨'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          setState(() {
            _previewFrame = null;
            _previewBadge = null;
            _previewTitleId = null;
            _previewTitleName = null;
            _previewTitleImageUrl = null;
            _previewVehicle = null;
            _previewEntryEffect = null;
            _previewMicFrame = null;
            _previewBubble = null;
            _previewSeat = null;
            _previewItemType = null;
            _previewItemData = null;
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
        }
      }
    }
  }

  Future<void> _deleteInventoryItem(String docId, String type) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('حذف مقتنى',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
            'هل تريد حذف هذا العنصر نهائياً؟ إذا كان مفعّلاً، سيعود المظهر إلى حالته الأصلية.',
            style: TextStyle(color: Colors.white70, fontSize: 14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white38))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child:
                const Text('حذف نهائي', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final userRef = _db.collection('users').doc(user.uid);
      final itemRef = userRef.collection('inventory').doc(docId);

      try {
        await _db.runTransaction((transaction) async {
          final itemSnapshot = await transaction.get(itemRef);
          final userSnapshot = await transaction.get(userRef);
          if (!itemSnapshot.exists || !userSnapshot.exists) {
            throw StateError('العنصر أو المستخدم غير موجود');
          }

          final item = itemSnapshot.data() ?? <String, dynamic>{};
          final userData = userSnapshot.data() ?? <String, dynamic>{};
          final updates = <String, dynamic>{};
          final imageUrl = item['imageUrl'];

          switch (type) {
            case 'frame':
              if (userData['currentFrame'] == imageUrl) {
                updates['currentFrame'] = FieldValue.delete();
              }
              break;
            case 'badge':
              final badge = item['icon'] ?? imageUrl ?? '';
              if (userData['activeBadge'] == badge) {
                updates['activeBadge'] = FieldValue.delete();
              }
              break;
            case 'vehicle':
              if (userData['activeVehicleUrl'] == imageUrl) {
                updates['activeVehicleUrl'] = FieldValue.delete();
                updates['activeVehicleType'] = FieldValue.delete();
              }
              break;
            case 'entry_effect':
              if (userData['entryEffect'] == imageUrl) {
                updates['entryEffect'] = FieldValue.delete();
              }
              break;
            case 'title':
              final titleId = item['titleId'] ?? docId;
              if (userData['activeTitleId'] == titleId) {
                updates['activeTitleId'] = FieldValue.delete();
                updates['activeTitleName'] = FieldValue.delete();
                updates['activeTitleImageUrl'] = FieldValue.delete();
              }
              break;
            case 'mic_frame':
              if (userData['currentMicFrame'] == item['itemKey']) {
                updates['currentMicFrame'] = FieldValue.delete();
              }
              break;
            case 'chat_bubble':
              if (userData['chatBubble'] == item['itemKey']) {
                updates['chatBubble'] = FieldValue.delete();
              }
              break;
            case 'royal_seat':
              if (userData['currentRoyalSeat'] == item['itemKey']) {
                updates['currentRoyalSeat'] = FieldValue.delete();
              }
              break;
            case 'elite_frame':
              if (userData['eliteFrameGif'] ==
                  (item['itemKey'] ?? item['imageUrl'])) {
                updates['eliteFrameGif'] = FieldValue.delete();
              }
              break;
            case 'military_frame':
              if (userData['militaryFrameGif'] ==
                  (item['itemKey'] ?? item['imageUrl'])) {
                updates['militaryFrameGif'] = FieldValue.delete();
              }
              break;
            case 'animated_profile':
              if (userData['animatedProfileGif'] ==
                  (item['itemKey'] ?? item['imageUrl'])) {
                updates['animatedProfileGif'] = FieldValue.delete();
              }
              break;
            case 'profile_deco':
              if (userData['profileDecoGif'] ==
                  (item['itemKey'] ?? item['imageUrl'])) {
                updates['profileDecoGif'] = FieldValue.delete();
              }
              break;
          }

          if (updates.isNotEmpty) {
            transaction.update(userRef, updates);
          }
          transaction.delete(itemRef);
        });

        if (mounted) {
          setState(() {
            _previewItemType = null;
            _previewItemData = null;
            _previewFrame = null;
            _previewBadge = null;
            _previewTitleId = null;
            _previewTitleName = null;
            _previewTitleImageUrl = null;
            _previewEntryEffect = null;
            _previewVehicle = null;
          });
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم حذف العنصر وإعادة مظهره إلى الحالة الأصلية'),
            backgroundColor: Colors.green,
          ));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر حذف العنصر: $e')),
          );
        }
      }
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
          builder: (context, snapshot) {
            final userData = snapshot.data;
            if (!snapshot.hasData) {
              return const Scaffold(
                  backgroundColor: Color(0xFF021412),
                  body: Center(
                      child: CircularProgressIndicator(color: Colors.amber)));
            }

            return Scaffold(
              backgroundColor: const Color(0xFF021412),
              body: SafeArea(
                child: Column(
                  children: [
                    _buildHeader(),
                    _buildTabs(),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildInventorySection(
                              userData!, 'frame', 'الإطارات', 3),
                          _buildInventorySection(
                              userData!, 'badge', 'الشارات', 3),
                          _buildInventorySection(
                              userData!, 'vehicle', 'المركبات', 3),
                          _buildInventorySection(
                              userData!, 'entry_effect', 'المؤثرات', 2),
                          _buildInventorySection(
                              userData!, 'title', 'الألقاب', 2),
                          _buildInventorySection(
                              userData!, 'mic_frame', 'إطارات المايك', 3),
                          _buildInventorySection(
                              userData!, 'chat_bubble', 'الفقاعات', 3),
                          _buildInventorySection(
                              userData!, 'royal_seat', 'مقاعد رويال', 3),
                          _buildInventorySection(
                              userData!, 'elite_frame', 'إطار النخبة', 3),
                          _buildInventorySection(
                              userData!, 'military_frame', 'الإطار العسكري', 3),
                          _buildInventorySection(
                              userData!, 'animated_profile', 'البروفايل المتحرك', 3),
                          _buildInventorySection(
                              userData!, 'profile_deco', 'زخارف البروفايل', 3),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
              icon: const Icon(Icons.arrow_back_ios,
                  color: Colors.white, size: 20),
              onPressed: () => Navigator.pop(context)),
          const Text('مظهري الملكي',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
          const Icon(Icons.auto_awesome, color: Colors.amber, size: 20),
        ],
      ),
    );
  }

  Widget _buildLivePreviewBox(UserModel userData) {
    String displayFrame = _previewFrame ?? userData.currentFrame ?? '';

    return Container(
      width: double.infinity,
      height: 90,
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(30),
        border:
            Border.all(color: Colors.amber.withValues(alpha: 0.2), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          RoyalFrameWidget(
            frameUrl: displayFrame.isNotEmpty ? displayFrame : null,
            size: 60,
            child: CircleAvatar(
              radius: 24,
              backgroundColor: Colors.white10,
              backgroundImage: (userData.profilePic.isNotEmpty &&
                      Uri.tryParse(userData.profilePic)?.host.isNotEmpty ==
                          true)
                  ? NetworkImage(userData.profilePic)
                  : null,
              child: (userData.profilePic.isEmpty ||
                      Uri.tryParse(userData.profilePic)?.host.isEmpty == true)
                  ? const Icon(Icons.person, color: Colors.white24, size: 32)
                  : null,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            userData.name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildBadgeDisplay(String badgeData) {
    bool isUrl = badgeData.startsWith('http');
    if (isUrl && Uri.tryParse(badgeData)?.host.isNotEmpty == true) {
      return SmartCachedImage(
          imageUrl: badgeData, width: 22, height: 22, fit: BoxFit.contain);
    }
    return Text(badgeData, style: const TextStyle(fontSize: 18));
  }

  /// حقول GIF للامتيازات الشكلية الأربعة
  String _gifFieldFor(String type) {
    switch (type) {
      case 'elite_frame':
        return 'eliteFrameGif';
      case 'military_frame':
        return 'militaryFrameGif';
      case 'animated_profile':
        return 'animatedProfileGif';
      case 'profile_deco':
        return 'profileDecoGif';
    }
    return '';
  }

  /// هل يملك المستخدم امتياز نوع عنصر GIF؟ (مستوى + تحكم يدوي من الأدمن)
  bool _hasGifPrivilege(String type, UserModel userData) {
    return RoyalPrivilegeService.hasPrivilege(
      userLevel: userData.userLevel,
      privilegeSettings:
          Map<String, dynamic>.from(userData.privilegeSettings),
      privileges: const [],
      id: type,
    );
  }

  Widget _buildTabs() {
    return TabBar(
      controller: _tabController,
      isScrollable: true,
      indicatorColor: Colors.amber,
      labelColor: Colors.amber,
      unselectedLabelColor: Colors.white24,
      indicatorWeight: 3,
      onTap: (index) {
        setState(() {
          _previewItemType = null;
          _previewItemData = null;
          _previewMicFrame = null;
          _previewBubble = null;
          _previewSeat = null;
        });
      },
      tabs: const [
        Tab(text: 'الإطارات'),
        Tab(text: 'الشارات'),
        Tab(text: 'مركباتي'),
        Tab(text: 'المؤثرات'),
        Tab(text: 'الألقاب'),
        Tab(text: 'إطارات المايك'),
        Tab(text: 'الفقاعات'),
        Tab(text: 'مقاعد رويال'),
        Tab(text: 'إطار النخبة'),
        Tab(text: 'الإطار العسكري'),
        Tab(text: 'بروفايل متحرك'),
        Tab(text: 'زخارف'),
      ],
    );
  }

  Widget _buildInventorySection(
      UserModel userData, String type, String title, int crossAxisCount) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _db
            .collection('users')
            .doc(userData.uid)
            .collection('inventory')
            .where('type', isEqualTo: type)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.amber));
          }
          final items = snapshot.data!.docs;

          if (items.isEmpty) {
            return Center(
                child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.inventory_2_outlined,
                    color: Colors.white10, size: 50),
                const SizedBox(height: 10),
                Text('لا توجد $title مقتناة حالياً',
                    style:
                        const TextStyle(color: Colors.white24, fontSize: 13)),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.pushNamed(context, '/store'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.05)),
                  child: const Text('اذهب للمتجر الملكي',
                      style: TextStyle(color: Colors.amber, fontSize: 12)),
                )
              ],
            ));
          }

          // إذا كان هناك عنصر يتم معاينته من نفس النوع، اعرضه فقط
          if (_previewItemType == type && _previewItemData != null) {
            return _buildItemPreviewView(_previewItemData!, type, userData);
          }

          // خلاف ذلك، اعرض الشبكة
          return GridView.builder(
            padding: const EdgeInsets.all(15),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.85),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index].data() as Map<String, dynamic>;
              return _buildItemCard(items[index].id, item, type, userData);
            },
          );
        });
  }

  Widget _buildItemPreviewView(
      Map<String, dynamic> item, String type, UserModel userData) {
    return Column(
      children: [
        Expanded(
          child: Center(
            child: _buildItemPreview(item, type,
                isLarge: true, userData: userData),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _previewItemType = null;
                    _previewItemData = null;
                    _previewTitleId = null;
                    _previewTitleName = null;
                    _previewTitleImageUrl = null;
                  });
                },
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('العودة للقائمة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.1),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(140, 45),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
              if (type == 'title')
                TextButton.icon(
                  onPressed: () => setState(() {
                    _previewTitleId = '';
                    _previewTitleName = '';
                    _previewTitleImageUrl = '';
                  }),
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                  label: const Text('إزالة اللقب'),
                  style:
                      TextButton.styleFrom(foregroundColor: Colors.redAccent),
                ),
              ElevatedButton.icon(
                onPressed: _applyAppearance,
                icon: const Icon(Icons.check, size: 18),
                label: const Text('تفعيل المظهر'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                  minimumSize: const Size(140, 45),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildItemCard(String docId, Map<String, dynamic> item, String type,
      UserModel userData) {
    final String itemIcon = item['icon'] ?? item['imageUrl'] ?? '';
    final String voiceKey = (item['itemKey'] ??
            item['imageUrl'] ??
            item['url'] ??
            '')
        .toString();
    final bool isGifType = _gifFieldFor(type).isNotEmpty;
    final bool gifLocked = isGifType && !_hasGifPrivilege(type, userData);

    // التحقق من الحالة النشطة في قاعدة البيانات
    final bool isCurrentActive =
        (type == 'frame' && userData.currentFrame == itemIcon) ||
            (type == 'badge' && userData.activeBadge == itemIcon) ||
            (type == 'title' &&
                userData.activeTitleId == (item['titleId'] ?? docId)) ||
            (type == 'entry_effect' && userData.entryEffect == itemIcon) ||
            (type == 'vehicle' && userData.activeVehicleUrl == itemIcon) ||
            (type == 'mic_frame' && userData.currentMicFrame == voiceKey) ||
            (type == 'chat_bubble' && userData.chatBubble == voiceKey) ||
            (type == 'royal_seat' && userData.currentRoyalSeat == voiceKey) ||
            (type == 'elite_frame' && userData.eliteFrameGif == voiceKey) ||
            (type == 'military_frame' &&
                userData.militaryFrameGif == voiceKey) ||
            (type == 'animated_profile' &&
                userData.animatedProfileGif == voiceKey) ||
            (type == 'profile_deco' && userData.profileDecoGif == voiceKey);

    final bool isPreviewing = (type == 'frame' && _previewFrame == itemIcon) ||
        (type == 'badge' && _previewBadge == itemIcon) ||
        (type == 'title' && _previewTitleId == (item['titleId'] ?? docId)) ||
        (type == 'entry_effect' && _previewEntryEffect == itemIcon) ||
        (type == 'vehicle' && _previewVehicle?['url'] == itemIcon) ||
        (type == 'mic_frame' && _previewMicFrame == voiceKey) ||
        (type == 'chat_bubble' && _previewBubble == voiceKey) ||
        (type == 'royal_seat' && _previewSeat == voiceKey) ||
        (isGifType &&
            _previewItemType == type &&
            (_previewItemData?['itemKey'] ?? '') == voiceKey);

    return GestureDetector(
      onTap: () {
        if (gifLocked) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('هذا العنصر يتطلب امتيازاً غير مفعّل لديك'),
              backgroundColor: Colors.redAccent));
          return;
        }
        setState(() {
          if (type == 'frame') _previewFrame = item['imageUrl'];
          if (type == 'badge') _previewBadge = item['icon'];
          if (type == 'title') {
            _previewTitleId = item['titleId'] ?? docId;
            _previewTitleName = item['name'] ?? '';
            _previewTitleImageUrl = item['imageUrl'] ?? '';
          }
          if (type == 'entry_effect') _previewEntryEffect = item['imageUrl'];
          if (type == 'vehicle') {
            _previewVehicle = {
              'url': item['imageUrl'],
              'type': item['vehicleType'] ?? 'gif'
            };
          }
          if (type == 'mic_frame') _previewMicFrame = voiceKey;
          if (type == 'chat_bubble') _previewBubble = voiceKey;
          if (type == 'royal_seat') _previewSeat = voiceKey;
          _previewItemType = type;
          _previewItemData = isGifType
              ? (Map.of(item)..['itemKey'] = voiceKey)
              : item;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: isPreviewing ? 0.08 : 0.04),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: isPreviewing
                ? Colors.amber
                : (isCurrentActive
                    ? Colors.green.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.05)),
            width: isPreviewing || isCurrentActive ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            if (isCurrentActive)
              Align(
                alignment: Alignment.topRight,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    borderRadius: BorderRadius.only(
                        topRight: Radius.circular(20),
                        bottomLeft: Radius.circular(10)),
                  ),
                  child: const Text('مفعل',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                child: gifLocked
                    ? const Center(
                        child: Icon(Icons.lock_outline,
                            color: Colors.white24, size: 34))
                  : _buildItemPreview(item, type, userData: userData),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(item['name'] ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: isPreviewing ? Colors.amber : Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 5),
                  GestureDetector(
                    onTap: () => _deleteInventoryItem(docId, type),
                    child: Icon(Icons.delete_outline,
                        color: Colors.redAccent.withValues(alpha: 0.5),
                        size: 16),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemPreview(Map<String, dynamic> item, String type,
      {bool isLarge = false, UserModel? userData}) {
    final double size = isLarge ? 200 : 80;
    final double radius = isLarge ? 75 : 30;
    final double profileRadius = size * 0.32;
    final double iconSize = isLarge ? 80 : 30;
    final double fontSize = isLarge ? 60 : 40;
    final double idIconSize = isLarge ? 40 : 20;
    final double idFontSize = isLarge ? 28 : 14;

    if (type == 'frame') {
      final String imageUrl = item['imageUrl'] ?? '';
      return RoyalFrameWidget(
        frameUrl: imageUrl.isNotEmpty ? imageUrl : null,
        size: size,
        fillChild: false,
        child: CircleAvatar(
          radius: profileRadius,
          backgroundColor: Colors.white10,
          backgroundImage: userData?.profilePic.isNotEmpty == true
              ? NetworkImage(userData!.profilePic)
              : null,
          child: userData?.profilePic.isNotEmpty == true
              ? null
              : Icon(Icons.person, color: Colors.white24, size: iconSize),
        ),
      );
    } else if (type == 'vehicle') {
      return AnimatedVehiclePreview(
          type: item['vehicleType'] ?? 'gif',
          url: item['imageUrl'],
          fit: BoxFit.contain);
    } else if (type == 'badge') {
      final String icon = item['icon'] ?? '';
      final bool isImage = item['isImage'] ?? icon.startsWith('http');
      if (isImage && Uri.tryParse(icon)?.host.isNotEmpty == true) {
        return SmartCachedImage(imageUrl: icon, fit: BoxFit.contain);
      } else {
        return Center(child: Text(icon, style: TextStyle(fontSize: fontSize)));
      }
    } else if (type == 'title') {
      final String imageUrl = item['imageUrl'] ?? '';
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: isLarge ? 220 : 80,
            height: isLarge ? 150 : 58,
            child: imageUrl.isNotEmpty &&
                    Uri.tryParse(imageUrl)?.host.isNotEmpty == true
                ? SmartCachedImage(imageUrl: imageUrl, fit: BoxFit.contain)
                : const Icon(Icons.military_tech,
                    color: Colors.amber, size: 36),
          ),
          const SizedBox(height: 6),
          Text(item['name'] ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.amber,
                  fontSize: isLarge ? 20 : 11,
                  fontWeight: FontWeight.bold)),
        ],
      );
    } else if (type == 'entry_effect') {
      final String url = item['imageUrl'] ?? '';
      if (Uri.tryParse(url)?.host.isNotEmpty == true) {
        return url.contains('.json')
            ? Lottie.network(url, fit: BoxFit.contain)
            : SmartCachedImage(imageUrl: url, fit: BoxFit.contain);
      } else {
        return const Icon(Icons.image, color: Colors.white10);
      }
    } else if (type == 'mic_frame') {
      final String key = (item['itemKey'] ?? '').toString();
      return SizedBox(
        width: size,
        height: size,
        child: MicFrameWidget(
          frameKey: key.isEmpty ? null : key,
          size: size,
          child: CircleAvatar(
            radius: radius * 0.8,
            backgroundColor: Colors.white10,
            child: Icon(Icons.mic, color: Colors.white24, size: iconSize * 0.6),
          ),
        ),
      );
    } else if (type == 'chat_bubble') {
      final String key = (item['itemKey'] ?? '').toString();
      if (key.startsWith('http')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(isLarge ? 24 : 12),
          child: SmartCachedImage(
            imageUrl: key,
            width: size,
            height: size * 0.7,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) =>
                const Icon(Icons.chat_bubble_outline, color: Colors.white10),
          ),
        );
      }
      final String bg = item['bubbleBg'] ?? item['bubbleBackground'] ?? '';
      final String textColor = item['bubbleText'] ?? item['bubbleTextColor'] ?? '';
      return Container(
        padding: EdgeInsets.symmetric(
            horizontal: isLarge ? 14 : 6, vertical: isLarge ? 8 : 4),
        decoration: BoxDecoration(
          color: colorFromHex(bg) ?? Colors.black87,
          borderRadius: BorderRadius.circular(isLarge ? 20 : 12),
          border: Border.all(color: Colors.white24, width: 1),
        ),
        child: Text(
          item['name'] ?? 'فقاعة',
          style: TextStyle(
            fontSize: isLarge ? 22 : 11,
            color: colorFromHex(textColor) ?? Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    } else if (type == 'royal_seat') {
      final String key = (item['itemKey'] ?? '').toString();
      final style = RoyalVoiceCatalog.royalSeatById(
          VoiceItemKey.isStyle(key) ? key.substring(6) : '');
      final Color a = style?.colorA ?? colorFromHex(item['colorA']) ?? const Color(0xFFFFD700);
      final Color b = style?.colorB ?? colorFromHex(item['colorB']) ?? const Color(0xFFB8860B);
      return Container(
        width: size,
        height: size * 0.8,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [a.withValues(alpha: 0.4), b.withValues(alpha: 0.8)],
          ),
          borderRadius: BorderRadius.circular(isLarge ? 40 : 18),
          border: Border.all(color: a, width: isLarge ? 6 : 3),
        ),
        child: Icon(style?.icon ?? Icons.chair, color: Colors.white, size: iconSize),
      );
    } else if (const {'elite_frame', 'military_frame'}.contains(type)) {
      final String url =
          (item['itemKey'] ?? item['imageUrl'] ?? item['url'] ?? '')
              .toString();
      if (url.startsWith('http')) {
        return RoyalAnimatedFrame(
          frameUrl: url,
          size: size,
          child: CircleAvatar(
            radius: profileRadius,
            backgroundColor: Colors.white10,
            backgroundImage: userData?.profilePic.isNotEmpty == true
                ? NetworkImage(userData!.profilePic)
                : null,
            child: userData?.profilePic.isNotEmpty == true
                ? null
                : Icon(Icons.person, color: Colors.white24, size: iconSize),
          ),
        );
      }
      return const Icon(Icons.gif, color: Colors.white24, size: 40);
    } else if (const {'animated_profile', 'profile_deco'}.contains(type)) {
      final String url =
          (item['itemKey'] ?? item['imageUrl'] ?? item['url'] ?? '')
              .toString();
      if (url.startsWith('http')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(isLarge ? 20 : 10),
          child: SmartNetworkImage(url,
              width: isLarge ? 220 : 90,
              height: isLarge ? 140 : 60,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  const Icon(Icons.gif, color: Colors.white24, size: 40)),
        );
      }
      return const Icon(Icons.gif, color: Colors.white24, size: 40);
    } else if (type == 'id_cover') {
      final String url = item['imageUrl'] ?? '';
      if (Uri.tryParse(url)?.host.isNotEmpty == true) {
        return IDAnimatedText(
          idValue: '123',
          iconSize: idIconSize,
          style: TextStyle(fontSize: idFontSize),
        );
      } else {
        return const Icon(Icons.image, color: Colors.white10);
      }
    } else {
      return (item['imageUrl'] != null &&
              Uri.tryParse(item['imageUrl'])?.host.isNotEmpty == true)
          ? SmartCachedImage(imageUrl: item['imageUrl'], fit: BoxFit.contain)
          : const Icon(Icons.image, color: Colors.white10);
    }
  }
}
