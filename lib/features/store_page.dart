import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:lottie/lottie.dart';
import 'dart:math' as math;
import '../theme/design_tokens.dart';
import '../theme/reusable_widgets.dart';
import '../services/firestore_service.dart';
import '../models/user_model.dart';
import '../models/frame_model.dart';
import '../widgets/royal_frame_widget.dart';
import '../widgets/animated_vehicle_preview.dart';
import '../widgets/effects_store_media.dart';
import '../widgets/feature_lock_wrapper.dart';
import '../widgets/purchase_feedback.dart';
import 'store/royal_voice_store_tab.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class StorePage extends StatefulWidget {
  const StorePage({super.key});

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late TabController _tabController;
  late TabController _idCategoryTabController;
  late TabController _roomIdCategoryTabController;
  late TabController _profileGifTabController;
  final FirestoreService _firestoreService = FirestoreService();
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');
  final List<String> _idCategories = [
    'مقترح',
    'الأفضل',
    'ملحمي',
    'نادر',
    'شائع',
    'ملكي'
  ];

  /// كاش للـ Firestore streams — StreamBuilder يعيد الاشتراك بالكامل
  /// كلما تغيّرت نسخة الـ stream، فأنشئها داخل build() كان يسبب
  /// resubscribe + وميض + رجوع لحالة التحميل عند كل rebuild للصفحة
  /// (وتتحدث وثيقة المستخدم كل ~دقيقة عبر lastSeen/watch_minutes).
  final Map<String, Stream<dynamic>> _streamCache = {};

  Stream<T> _stableStream<T>(String key, Stream<T> Function() create) {
    final cached = _streamCache[key];
    if (cached != null) return cached as Stream<T>;
    final stream = create();
    _streamCache[key] = stream;
    return stream;
  }

  Stream<QuerySnapshot> _inventoryStream(String uid) => _stableStream(
      'inv:$uid',
      () => _db
          .collection('users')
          .doc(uid)
          .collection('inventory')
          .snapshots());

  @override
  bool get wantKeepAlive => true;

  int _lastIdCategoryIndex = 0;
  int _lastRoomIdCategoryIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 12, vsync: this);
    _idCategoryTabController =
        TabController(length: _idCategories.length, vsync: this);
    _roomIdCategoryTabController =
        TabController(length: _idCategories.length, vsync: this);
    _profileGifTabController = TabController(length: 4, vsync: this);
    // شبكة الأرقام المميزة تعتمد على index التبويب — بدون setState
    // هنا لا تتحدث القائمة عند التنقل بين الفئات
    _idCategoryTabController.addListener(() {
      if (_idCategoryTabController.index != _lastIdCategoryIndex &&
          mounted) {
        _lastIdCategoryIndex = _idCategoryTabController.index;
        setState(() {});
      }
    });
    _roomIdCategoryTabController.addListener(() {
      if (_roomIdCategoryTabController.index != _lastRoomIdCategoryIndex &&
          mounted) {
        _lastRoomIdCategoryIndex = _roomIdCategoryTabController.index;
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _idCategoryTabController.dispose();
    _roomIdCategoryTabController.dispose();
    _profileGifTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final user = FirebaseAuth.instance.currentUser;
    return FeatureLockWrapper(
      lockField: 'isStoreLocked',
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: DesignTokens.backgroundDarkDeep,
          body: StableStreamBuilder<UserModel>(
              stream: user != null
                  ? _stableStream('userData:${user.uid}',
                      () => _firestoreService.streamUserData(user.uid))
                  : null,
              builder: (context, snapshot) {
                final userData = snapshot.data;
                return CustomScrollView(
                  slivers: [
                    _buildRoyalSliverAppBar(userData),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SliverAppBarDelegate(
                        TabBar(
                          controller: _tabController,
                          isScrollable: true,
                          indicatorColor: DesignTokens.primaryGold,
                          labelColor: DesignTokens.primaryGold,
                          unselectedLabelColor: DesignTokens.neutralGray500,
                          labelStyle: const TextStyle(
                            fontFamily: DesignTokens.primaryFont,
                            fontWeight: DesignTokens.fontWeightBold,
                          ),
                          unselectedLabelStyle: const TextStyle(
                            fontFamily: DesignTokens.primaryFont,
                            fontWeight: DesignTokens.fontWeightNormal,
                          ),
                          tabs: const [
                            Tab(text: 'الإطارات'),
                            Tab(text: 'الألقاب'),
                            Tab(text: 'المركبات'),
                            Tab(text: 'المؤثرات'),
                            Tab(text: 'الشارات'),
                            Tab(text: 'الأرقام المميزة'),
                            Tab(text: 'ايديات الغرف'),
                            Tab(text: 'التوثيق'),
                            Tab(text: 'موضوعات الغرف'),
                            Tab(text: 'تثبيت الغرف'),
                            Tab(text: 'المايك والفقاعات والمقاعد'),
                            Tab(text: 'زخارف البروفايل'),
                          ],
                        ),
                      ),
                    ),
                    SliverFillRemaining(
                      child: TabBarView(
                        key: const PageStorageKey<String>('store_main_tabs'),
                        controller: _tabController,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicFramesGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildTitlesSection(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicVehiclesGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicEntryEffectsGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildBadgesSection(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicSpecialIdGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicRoomIdGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicVerificationGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildDynamicRoomThemesGrid(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildRoomPinningSection(userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: RoyalVoiceStoreTab(userData: userData),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 80),
                            child: _buildProfileGifsSection(userData),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
        ),
      ),
    );
  }

  Widget _buildDynamicVehiclesGrid(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _stableStream(
            'vehicles',
            () => _db
                .collection('vehicles')
                .where('isActive', isEqualTo: true)
                .snapshots()),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const RoyalLoadingIndicator();
          }
          if (snapshot.hasError) {
            return _buildErrorState();
          }
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return _buildEmptyState('لا توجد مركبات متاحة حالياً');
          }
          return StableStreamBuilder<QuerySnapshot>(
            stream: userData == null ? null : _inventoryStream(userData.uid),
            builder: (context, invSnapshot) {
              final ownedUrls = <String>{};
              for (final d in invSnapshot.data?.docs ?? []) {
                final u =
                    (d.data() as Map<String, dynamic>)['imageUrl'];
                if (u is String && u.isNotEmpty) ownedUrls.add(u);
              }
              return GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        childAspectRatio: 0.8,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data =
                      docs[index].data() as Map<String, dynamic>;
                  return _buildVehicleStoreCard(
                      docs[index].id, data, userData,
                      ownedUrls.contains(data['url'] ?? ''));
                },
              );
            },
          );
        });
  }

  Widget _buildVehicleStoreCard(
      String id, Map<String, dynamic> data, UserModel? userData, bool isOwned) {
    String url = data['url'] ?? '';
    String type = data['type'] ?? 'gif';
    int price = (data['price'] ?? 0).toInt();

    return Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isOwned
                    ? DesignTokens.primarySapphireLight.withValues(alpha: 0.3)
                    : DesignTokens.neutralWhite.withValues(alpha: 0.05),
              ),
              boxShadow: const [
                BoxShadow(
                    color: Colors.black38, blurRadius: 6, offset: Offset(0, 2))
              ],
            ),
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(colors: [
                        DesignTokens.primarySapphire.withValues(alpha: 0.1),
                        Colors.transparent
                      ]),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: EffectsStoreMedia(
                        effectId: data['effectId']?.toString() ?? id,
                        effectVersion:
                            (data['effectVersion'] as num?)?.toInt(),
                        kind: 'vehicle',
                        mediaType: type,
                        fallbackImageUrl: type == 'video' ? '' : url,
                        fallbackVideoUrl: type == 'video' ? url : '',
                        lottieUrl: type == 'lottie' ? url : '',
                        fit: BoxFit.contain,
                        waitForDownload: type != 'video',
                        placeholder: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2)),
                        errorWidget: const Icon(Icons.broken_image,
                            color: Colors.white10, size: 40),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                BodyText(data['name'] ?? 'مركبة ملكية',
                    fontSize: 10,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    fontWeight: DesignTokens.fontWeightBold),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.stars_rounded,
                        color: DesignTokens.primaryGold, size: 10),
                    const SizedBox(width: 2),
                    CaptionText('$price',
                        fontSize: 8,
                        color: DesignTokens.primaryGold,
                        fontWeight: FontWeight.bold),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: RoyalButton(
                    height: 24,
                    onPressed: isOwned
                        ? null
                        : () => _showVehiclePreviewDialog(id, data, userData),
                    label: isOwned ? 'مملوكة' : 'عرض',
                    fontSize: 9,
                    gradient: isOwned
                        ? [
                            DesignTokens.neutralGray700,
                            DesignTokens.neutralGray800
                          ]
                        : [
                            DesignTokens.primarySapphireLight,
                            DesignTokens.primarySapphire
                          ],
                  ),
                ),
              ],
            ),
          );
  }

  void _showVehiclePreviewDialog(
      String id, Map<String, dynamic> data, UserModel? userData) {
    String url = data['url'] ?? '';
    String type = data['type'] ?? 'gif';
    int price = (data['price'] ?? 0).toInt();
    String name = data['name'] ?? 'مركبة ملكية';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
                color: DesignTokens.primaryGold.withValues(alpha: 0.3))),
        title: Center(
          child: Text(name,
              style: const TextStyle(
                  color: DesignTokens.primaryGold,
                  fontWeight: FontWeight.bold,
                  fontSize: 18)),
        ),
        content: SizedBox(
          width: 300,
          height: 250,
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(colors: [
                DesignTokens.primarySapphire.withValues(alpha: 0.1),
                Colors.transparent
              ]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AnimatedVehiclePreview(
                type: type,
                url: url,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white38)),
          ),
          RoyalButton(
            label: 'شراء - $price كوينز',
            onPressed: () {
              Navigator.pop(ctx);
              _purchaseVehicle(id, data, userData);
            },
            gradient: const [
              DesignTokens.primaryGold,
              DesignTokens.primarySapphireLight
            ],
          ),
        ],
      ),
    );
  }

  void _purchaseVehicle(
      String id, Map<String, dynamic> data, UserModel? user) async {
    if (user == null) return;
    int price = (data['price'] ?? 0).toInt();
    if (user.stars < price) {
      showInsufficientFundsSheet(context);
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => RoyalConfirmDialog(
        title: 'اقتناء مركبة',
        message: 'هل تريد شراء مركبة (${data['name']}) مقابل $price كوينز؟',
        confirmLabel: 'شراء',
        icon: Icons.directions_car,
        onConfirm: () async {
          Navigator.pop(ctx);
          try {
            await _functions.httpsCallable('purchaseVehicle').call({
              'vehicleId': id,
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('مبروك! تم إضافة العنصر إلى مرآبك الخاص 🏎️'),
                  backgroundColor: DesignTokens.primarySapphireLight));
            }
          } catch (e) {
            if (mounted) {
              showPurchaseError(context, e, fallback: 'حدث خطأ');
            }
          }
        },
      ),
    );
  }

  Widget _buildDynamicFramesGrid(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _stableStream(
            'frames',
            () => _db
                .collection('frames')
                .where('isActive', isEqualTo: true)
                .snapshots()),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const RoyalLoadingIndicator();
          }
          if (snapshot.hasError) {
            return _buildErrorState();
          }
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return _buildEmptyState('لا توجد إطارات متاحة حالياً');
          }
          return StableStreamBuilder<QuerySnapshot>(
            stream: userData == null ? null : _inventoryStream(userData.uid),
            builder: (context, invSnapshot) {
              final ownedUrls = <String>{};
              for (final d in invSnapshot.data?.docs ?? []) {
                final u =
                    (d.data() as Map<String, dynamic>)['imageUrl'];
                if (u is String && u.isNotEmpty) ownedUrls.add(u);
              }
              return GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        childAspectRatio: 0.8,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final docSnap = docs[index]
                      as DocumentSnapshot<Map<String, dynamic>>;
                  final frame = FrameModel.fromFirestore(docSnap);
                  return _buildFrameStoreCard(
                      frame,
                      userData,
                      ownedUrls.contains(frame.imageUrl) ||
                          userData?.currentFrame == frame.imageUrl,
                      effectId: docSnap.id);
                },
              );
            },
          );
        });
  }

  Widget _buildFrameStoreCard(
      FrameModel frame, UserModel? userData, bool isOwned,
      {String? effectId}) {
    return RoyalCard(
            padding: const EdgeInsets.all(6),
            margin: EdgeInsets.zero,
            backgroundColor:
                DesignTokens.backgroundDarkMedium.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => _showFramePreviewDialog(
                      frame,
                      userData,
                      isOwned,
                      effectId: effectId,
                    ),
                    child: RoyalFrameWidget(
                      frameUrl: frame.imageUrl,
                      size: 60,
                      effectId: effectId,
                      effectKind: 'frame',
                      child: CircleAvatar(
                        radius: 19,
                        backgroundColor: DesignTokens.neutralWhite
                            .withValues(alpha: 0.05),
                        backgroundImage:
                            userData?.profilePic.isNotEmpty == true
                                ? NetworkImage(userData!.profilePic)
                                : null,
                        child: userData?.profilePic.isNotEmpty == true
                            ? null
                            : const Icon(Icons.person,
                                color: DesignTokens.neutralGray700,
                                size: 20),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                BodyText(frame.name,
                    textAlign: TextAlign.center,
                    fontSize: 10,
                    fontWeight: DesignTokens.fontWeightBold),
                CaptionText('${frame.price} نقطة',
                    fontSize: 8, color: DesignTokens.primaryGold),
                const SizedBox(height: 6),
                RoyalButton(
                  height: 24,
                  onPressed: isOwned
                      ? null
                      : () => _showFramePreviewDialog(
                          frame,
                          userData,
                          isOwned,
                          effectId: effectId,
                        ),
                  label: isOwned ? 'تملكه ✅' : 'عرض',
                  fontSize: 9,
                  gradient: isOwned
                      ? [
                          DesignTokens.semanticDisabled,
                          DesignTokens.semanticDisabled.withValues(alpha: 0.6)
                        ]
                      : null,
                ),
              ],
            ),
          );
  }

  void _showFramePreviewDialog(
      FrameModel frame, UserModel? userData, bool isOwned,
      {String? effectId}) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'معاينة الإطار',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              RoyalFrameWidget(
                frameUrl: frame.imageUrl,
                size: 200,
                effectId: effectId,
                effectKind: 'frame',
                child: CircleAvatar(
                  radius: 64,
                  backgroundColor:
                      DesignTokens.neutralWhite.withValues(alpha: 0.05),
                  backgroundImage: userData?.profilePic.isNotEmpty == true
                      ? NetworkImage(userData!.profilePic)
                      : null,
                  child: userData?.profilePic.isNotEmpty == true
                      ? null
                      : const Icon(Icons.person,
                          color: DesignTokens.neutralGray700, size: 52),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                frame.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${frame.effectivePrice} نقطة',
                style: const TextStyle(
                  color: DesignTokens.primaryGold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'إغلاق',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  if (!isOwned)
                    ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _purchaseFrameDirect(frame, userData);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD4AF37),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                      ),
                      child: const Text(
                        'شراء',
                        style: TextStyle(
                            color: Colors.black, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _purchaseFrameDirect(FrameModel frame, UserModel? user) async {
    if (user == null) return;
    final finalPrice = frame.effectivePrice;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('اقتناء إطار ملكي',
            style: TextStyle(color: Colors.white)),
        content: Text(
            'هل تريد شراء إطار (${frame.name}) مقابل $finalPrice نقطة؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37)),
            child: const Text('شراء', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _functions.httpsCallable('purchaseCatalogItem').call({
          'collection': 'frames',
          'itemId': frame.id,
          'currency': 'points',
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('تم شراء الإطار بنجاح ✨'),
              backgroundColor: Colors.green));
        }
      } catch (e) {
        if (mounted) {
          showPurchaseError(context, e, fallback: 'حدث خطأ');
        }
      }
    }
  }

  Widget _buildDynamicRoomThemesGrid(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _stableStream(
            'roomThemes',
            () => _db
                .collection('room_themes')
                .orderBy('createdAt', descending: true)
                .snapshots()),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const RoyalLoadingIndicator();
          }
          if (snapshot.hasError) {
            return _buildErrorState();
          }
          final docs = (snapshot.data?.docs ?? [])
              .where((d) =>
                  (d.data() as Map<String, dynamic>)['isActive'] != false)
              .toList();
          if (docs.isEmpty) {
            return _buildEmptyState('لا توجد موضوعات غرف متاحة حالياً');
          }
          return GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 0.8,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              return _buildRoomThemeCard(docs[index].id, data, userData);
            },
          );
        });
  }

  Widget _buildRoomThemeCard(
      String id, Map<String, dynamic> data, UserModel? userData) {
    final String imageUrl = data['imageUrl'] ?? data['url'] ?? '';
    final String name = data['name'] ?? 'ثيم ملكي';
    final double price = (data['price'] ?? 0).toDouble();
    final String currencyType = data['currencyType'] ?? 'coins';

    return StableStreamBuilder<DocumentSnapshot>(
        stream: userData != null
            ? _stableStream(
                'ownedTheme:${userData.uid}:$id',
                () => _db
                    .collection('users')
                    .doc(userData.uid)
                    .collection('owned_themes')
                    .doc(id)
                    .snapshots())
            : null,
        builder: (context, snapshot) {
          bool isOwned = snapshot.hasData && snapshot.data!.exists;

          return StableStreamBuilder<QuerySnapshot>(
              stream: (!isOwned && userData != null && imageUrl.isNotEmpty)
                  ? _stableStream(
                      'ownedThemeUrl:${userData.uid}:$imageUrl',
                      () => _db
                          .collection('users')
                          .doc(userData.uid)
                          .collection('owned_themes')
                          .where('imageUrl', isEqualTo: imageUrl)
                          .snapshots())
                  : null,
              builder: (context, urlSnap) {
                if (urlSnap.hasData && urlSnap.data!.docs.isNotEmpty) {
                  isOwned = true;
                }

                return GestureDetector(
                  onTap: () => _showThemePreview(imageUrl, name, price.toInt(),
                      currencyType, isOwned, id, data, userData),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isOwned
                            ? Colors.green.withValues(alpha: 0.3)
                            : DesignTokens.neutralWhite.withValues(alpha: 0.05),
                      ),
                      boxShadow: const [
                        BoxShadow(
                            color: Colors.black26,
                            blurRadius: 6,
                            offset: Offset(0, 2))
                      ],
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: EffectsStoreMedia(
                                effectId: data['effectId']?.toString() ?? id,
                                effectVersion:
                                    (data['effectVersion'] as num?)?.toInt(),
                                kind: 'room_theme',
                                fallbackImageUrl: imageUrl,
                                fallbackVideoUrl:
                                    data['videoUrl']?.toString() ?? '',
                                mediaType: imageUrl.toLowerCase().endsWith('.gif')
                                    ? 'gif'
                                    : '',
                                fit: BoxFit.cover,
                                waitForDownload: true,
                                placeholder: const Center(
                                    child: CircularProgressIndicator(
                                        strokeWidth: 1.5)),
                                errorWidget: const Icon(Icons.broken_image,
                                    color: DesignTokens.neutralGray700),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        BodyText(name,
                            fontSize: 10,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            fontWeight: DesignTokens.fontWeightBold),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              currencyType == 'gems'
                                  ? Icons.diamond
                                  : Icons.monetization_on,
                              color: currencyType == 'gems'
                                  ? Colors.cyan
                                  : DesignTokens.primaryGold,
                              size: 10,
                            ),
                            const SizedBox(width: 2),
                            CaptionText(
                                '$price ${currencyType == 'gems' ? 'جواهر' : 'كوينز'}',
                                fontSize: 8,
                                color: currencyType == 'gems'
                                    ? Colors.cyan
                                    : DesignTokens.primaryGold,
                                fontWeight: FontWeight.bold),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: RoyalButton(
                            height: 24,
                            onPressed: isOwned
                                ? null
                                : () => _purchaseRoomTheme(id, data, userData),
                            label: isOwned ? 'مملوك ✅' : 'اقتناء',
                            fontSize: 9,
                            gradient: isOwned
                                ? [
                                    DesignTokens.neutralGray700,
                                    DesignTokens.neutralGray800
                                  ]
                                : [
                                    DesignTokens.primaryGold,
                                    DesignTokens.primarySapphireLight
                                  ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              });
        });
  }

  void _showThemePreview(
      String imageUrl,
      String name,
      int price,
      String currency,
      bool isOwned,
      String id,
      Map<String, dynamic> data,
      UserModel? userData) {
    showDialog(
      context: context,
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(ctx),
              child: Container(
                color: Colors.black.withValues(alpha: 0.95),
                child: Center(
                  child: SmartCachedImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.of(ctx).padding.top + 20,
            left: 20,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 40,
            right: 40,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.none)),
                const SizedBox(height: 20),
                if (!isOwned)
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton.icon(
                      icon: Icon(
                          currency == 'gems' ? Icons.diamond : Icons.stars,
                          color: Colors.black),
                      label: Text(
                          'اقتناء مقابل $price ${currency == 'gems' ? 'جوهرة' : 'كوينز'}',
                          style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 18)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: DesignTokens.primaryGold,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _purchaseRoomTheme(id, data, userData);
                      },
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 30, vertical: 15),
                    decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(30)),
                    child: const Text('أنت تملك هذا الموضوع بالفعل ✅',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _purchaseRoomTheme(
      String id, Map<String, dynamic> data, UserModel? user) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final scaffold = ScaffoldMessenger.of(context);
    if (currentUser == null || user == null || user.uid.isEmpty) {
      if (mounted) {
        scaffold.showSnackBar(const SnackBar(
            content: Text('يجب تسجيل الدخول أولاً'),
            backgroundColor: Colors.red));
      }
      return;
    }

    final String currencyType = data['currencyType'] ?? 'coins';
    double price = (data['price'] ?? 0).toDouble();

    if (currencyType == 'gems' && user.points < price) {
      if (mounted) {
        showInsufficientFundsSheet(context);
      }
      return;
    } else if (currencyType == 'coins' && user.stars < price) {
      if (mounted) {
        showInsufficientFundsSheet(context);
      }
      return;
    }

    if (!mounted) return;

    final confirmFuture = showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('اقتناء موضوع غرفة',
            style: TextStyle(color: Colors.white)),
        content: Text(
            'هل تريد الشراء مقابل $price ${currencyType == 'gems' ? 'جواهر' : 'كوينز'}؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37)),
            child: const Text('شراء', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
    final confirm = await confirmFuture;

    if (!mounted) return;

    if (confirm == true) {
      try {
        await _functions.httpsCallable('purchaseRoomTheme').call({
          'themeId': id,
        });
        if (mounted) {
          scaffold.showSnackBar(const SnackBar(
              content: Text('تمت الإضافة لمقتنياتك بنجاح ✨'),
              backgroundColor: DesignTokens.primaryGold));
        }
      } catch (e) {
        if (mounted) {
          showPurchaseError(context, e, fallback: 'حدث خطأ');
        }
      }
    }
  }

  Widget _buildTitlesSection(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stableStream(
          'titles',
          () => _db
              .collection('titles')
              .where('isActive', isEqualTo: true)
              .snapshots()),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }
        if (snapshot.hasError) return _buildErrorState();
        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) return _buildEmptyState('لا توجد ألقاب متاحة حالياً');

        return StableStreamBuilder<QuerySnapshot>(
          stream: userData == null ? null : _inventoryStream(userData.uid),
          builder: (context, invSnapshot) {
            final ownedTitleIds = <String>{};
            for (final d in invSnapshot.data?.docs ?? []) {
              final m = d.data() as Map<String, dynamic>;
              if (m['type'] == 'title') ownedTitleIds.add(d.id);
            }
            return GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      childAspectRatio: 0.8,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8),
              itemCount: docs.length,
              itemBuilder: (context, index) => _buildTitleStoreCard(
                  docs[index].id,
                  docs[index].data(),
                  userData,
                  ownedTitleIds.contains(docs[index].id)),
            );
          },
        );
      },
    );
  }

  Widget _buildTitleStoreCard(String titleId, Map<String, dynamic> data,
      UserModel? userData, bool isOwned) {
    final title = _StoreTitle.fromMap(titleId, data);
    final titleName = data['name']?.toString() ?? 'لقب ملكي';
    final price = title.price;

    {
      return RoyalCard(
          padding: const EdgeInsets.all(6),
          margin: EdgeInsets.zero,
          backgroundColor:
              DesignTokens.backgroundDarkMedium.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          child: Column(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _showTitlePreviewDialog(title, isOwned),
                  child: Center(
                    child: title.imageUrl.isEmpty
                        ? const Icon(Icons.military_tech,
                            color: Colors.amber, size: 42)
                        : EffectsStoreMedia(
                            effectId: data['effectId']?.toString() ?? titleId,
                            effectVersion:
                                (data['effectVersion'] as num?)?.toInt(),
                            kind: 'title',
                            fallbackImageUrl: title.imageUrl,
                            fit: BoxFit.contain,
                            placeholder: const SizedBox.shrink(),
                            errorWidget: const Icon(Icons.broken_image,
                                color: Colors.white38),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              BodyText(titleName,
                  textAlign: TextAlign.center,
                  fontSize: 10,
                  fontWeight: DesignTokens.fontWeightBold),
              CaptionText('$price نقطة',
                  fontSize: 8, color: DesignTokens.primaryGold),
              const SizedBox(height: 6),
              RoyalButton(
                height: 24,
                onPressed: isOwned || userData == null
                    ? null
                    : () => _showTitlePreviewDialog(title, isOwned),
                label: isOwned ? 'تملكه ✅' : 'عرض',
                fontSize: 9,
                gradient: isOwned
                    ? [
                        DesignTokens.semanticDisabled,
                        DesignTokens.semanticDisabled.withValues(alpha: 0.6)
                      ]
                    : null,
              ),
            ],
          ),
        );
    }
  }

  void _showTitlePreviewDialog(_StoreTitle title, bool isOwned) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('معاينة اللقب',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              SizedBox(
                width: 200,
                height: 140,
                child: title.imageUrl.isNotEmpty
                    ? SmartCachedImage(
                        imageUrl: title.imageUrl,
                        fit: BoxFit.contain,
                        errorWidget: (context, url, error) => const Icon(
                            Icons.broken_image,
                            color: Colors.white38,
                            size: 60),
                      )
                    : const Icon(Icons.military_tech,
                        color: Colors.amber, size: 72),
              ),
              const SizedBox(height: 14),
              Text(title.name,
                  style: const TextStyle(color: Colors.white, fontSize: 18)),
              const SizedBox(height: 8),
              Text('${title.price} نقطة',
                  style: const TextStyle(
                      color: DesignTokens.primaryGold, fontSize: 16)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text(
                      'إغلاق',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  if (!isOwned)
                    ElevatedButton(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        final user = FirebaseAuth.instance.currentUser;
                        if (user != null) _purchaseTitle(title, user.uid);
                      },
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD4AF37)),
                      child: const Text('شراء',
                          style: TextStyle(color: Colors.black)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _purchaseTitle(_StoreTitle title, String userId) async {
    try {
      await _functions.httpsCallable('purchaseCatalogItem').call({
        'collection': 'titles',
        'itemId': title.id,
        'currency': 'points',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم شراء اللقب وإضافته إلى مظهري'),
            backgroundColor: Colors.green));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر شراء اللقب: $error'),
            backgroundColor: Colors.red));
      }
    }
  }

  /// قسم زخارف البروفايل المتحركة (GIF) — مجموعة profile_gifs
  /// تُصنّف حسب kind: elite_frame | military_frame | animated_profile | profile_deco
  Widget _buildProfileGifsSection(UserModel? userData) {
    const kindLabels = {
      'elite_frame': 'إطار النخبة',
      'military_frame': 'الإطار العسكري',
      'animated_profile': 'بروفايل متحرك',
      'profile_deco': 'زخارف البروفايل',
    };
    final uid = userData?.uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
    return StableStreamBuilder<QuerySnapshot>(
      stream: _stableStream(
          'profileGifs', () => _db.collection('profile_gifs').snapshots()),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }
        if (snap.hasError) return _buildErrorState();
        final docs = (snap.data?.docs ?? [])
            .where((d) => (d.data() as Map<String, dynamic>)['isActive'] != false)
            .toList();
        if (docs.isEmpty) {
          return _buildEmptyState('لا توجد زخارف متاحة حالياً');
        }
        // مفاتيح الملكية: type|itemKey أو type|imageUrl
        return StableStreamBuilder<QuerySnapshot>(
          stream: uid.isEmpty
              ? null
              : _stableStream(
                  'invGif:$uid',
                  () => _db
                      .collection('users')
                      .doc(uid)
                      .collection('inventory')
                      .where('type',
                          whereIn: kindLabels.keys.toList())
                      .snapshots()),
          builder: (context, invSnap) {
            final owned = <String>{};
            for (final d in invSnap.data?.docs ?? []) {
              final m = d.data() as Map<String, dynamic>;
              final t = (m['type'] ?? '').toString();
              final k = (m['itemKey'] ?? m['imageUrl'] ?? '').toString();
              if (k.isNotEmpty) owned.add('$t|$k');
            }
            // تجميع حسب النوع
            final byKind = <String, List<QueryDocumentSnapshot>>{};
            for (final d in docs) {
              final kind =
                  ((d.data() as Map<String, dynamic>)['kind'] ?? '')
                      .toString();
              if (!kindLabels.containsKey(kind)) continue;
              byKind.putIfAbsent(kind, () => []).add(d);
            }
            return Column(
              children: [
                TabBar(
                  controller: _profileGifTabController,
                  isScrollable: true,
                  indicatorColor: DesignTokens.primaryGold,
                  labelColor: DesignTokens.primaryGold,
                  unselectedLabelColor: DesignTokens.neutralGray500,
                  labelStyle: const TextStyle(
                    fontFamily: DesignTokens.primaryFont,
                    fontWeight: DesignTokens.fontWeightBold,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontFamily: DesignTokens.primaryFont,
                    fontWeight: DesignTokens.fontWeightNormal,
                  ),
                  tabs: const [
                    Tab(text: 'إطار النخبة'),
                    Tab(text: 'الإطار العسكري'),
                    Tab(text: 'بروفايل متحرك'),
                    Tab(text: 'زخارف البروفايل'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _profileGifTabController,
                    children: [
                      for (final kind in kindLabels.keys)
                        _buildProfileGifsGrid(
                            byKind[kind] ?? const [], kind, owned),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildProfileGifsGrid(List<QueryDocumentSnapshot> docs, String kind,
      Set<String> owned) {
    if (docs.isEmpty) {
      return _buildEmptyState('لا توجد عناصر في هذا القسم حالياً');
    }
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.72,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: docs.length,
      itemBuilder: (context, i) =>
          _buildProfileGifCard(docs[i], kind, owned),
    );
  }

  Widget _buildProfileGifCard(QueryDocumentSnapshot doc, String kind,
      Set<String> owned) {
    final d = doc.data() as Map<String, dynamic>;
    final name = (d['name'] ?? 'زخرفة').toString();
    final imageUrl =
        (d['imageUrl'] ?? d['url'] ?? '').toString();
    final price = (d['price'] ?? d['coinsPrice'] ?? 0).toInt();
    final isOwned = owned.contains('$kind|$imageUrl');
    // البروفايل المتحرك وزخارف البروفايل صور أفقية عريضة —
    // تُعرض كمستطيل contain حتى لا تُقص جزء من الزخرفة
    final isWide = kind == 'animated_profile' || kind == 'profile_deco';

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _showProfileGifPreview(doc, kind, isOwned),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (imageUrl.isNotEmpty)
              isWide
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: double.infinity,
                        height: 58,
                        color: Colors.black.withValues(alpha: 0.25),
                        padding: const EdgeInsets.all(4),
                        child: EffectsStoreMedia(
                          effectId: d['effectId']?.toString() ?? doc.id,
                          effectVersion:
                              (d['effectVersion'] as num?)?.toInt(),
                          kind: 'profile_gif',
                          fallbackImageUrl: imageUrl,
                          fit: BoxFit.contain,
                          placeholder: const Center(
                              child: CircularProgressIndicator(
                                  color: Colors.amber, strokeWidth: 2)),
                          errorWidget: const Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white24,
                              size: 32),
                        ),
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: EffectsStoreMedia(
                        effectId: d['effectId']?.toString() ?? doc.id,
                        effectVersion:
                            (d['effectVersion'] as num?)?.toInt(),
                        kind: 'profile_gif',
                        fallbackImageUrl: imageUrl,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        placeholder: const SizedBox(
                            width: 64,
                            height: 64,
                            child: Center(
                                child: CircularProgressIndicator(
                                    color: Colors.amber, strokeWidth: 2))),
                        errorWidget: const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white24,
                            size: 40),
                      ),
                    )
            else
              const Icon(Icons.emoji_events_outlined,
                  color: Colors.white24, size: 40),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 2),
            Text('$price نقطة',
                style: const TextStyle(
                    color: DesignTokens.primaryGold,
                    fontSize: 10,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: RoyalButton(
                  height: 26,
                  fontSize: 10,
                  onPressed: isOwned
                      ? null
                      : () => _purchaseProfileGif(doc, kind),
                  label: isOwned ? 'مملوك ✅' : 'شراء',
                  gradient: isOwned
                      ? [
                          DesignTokens.semanticDisabled,
                          DesignTokens.semanticDisabled
                              .withValues(alpha: 0.6)
                        ]
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  void _showProfileGifPreview(
      QueryDocumentSnapshot doc, String kind, bool isOwned) {
    final d = doc.data() as Map<String, dynamic>;
    final name = (d['name'] ?? 'زخرفة').toString();
    final imageUrl = (d['imageUrl'] ?? d['url'] ?? '').toString();
    final price = (d['price'] ?? d['coinsPrice'] ?? 0).toInt();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12121E),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
              top: Radius.circular(DesignTokens.borderRadiusXl3))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 16),
              Text(name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('$price نقطة',
                  style: const TextStyle(
                      color: DesignTokens.primaryGold,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              // معاينة حية: الإطارات دائرية كصورة البروفايل،
              // بينما البروفايل المتحرك والزخارف تُعرض كمستطيل أفقي كامل
              if (kind == 'animated_profile' || kind == 'profile_deco')
                Container(
                  width: 260,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: DesignTokens.primaryGold.withValues(alpha: 0.6),
                        width: 3),
                    boxShadow: [
                      BoxShadow(
                          color: DesignTokens.primaryGold.withValues(alpha: 0.3),
                          blurRadius: 20,
                          spreadRadius: 2)
                    ],
                  ),
                  padding: const EdgeInsets.all(6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: imageUrl.isNotEmpty
                        ? SmartCachedImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.contain,
                            placeholder: (_, __) => const Center(
                                child: CircularProgressIndicator(
                                    color: Colors.amber)),
                            errorWidget: (_, __, ___) => const Icon(
                                Icons.broken_image,
                                color: Colors.white24,
                                size: 50),
                          )
                        : const Icon(Icons.person,
                            color: Colors.white24, size: 50),
                  ),
                )
              else
                Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: DesignTokens.primaryGold.withValues(alpha: 0.6),
                        width: 4),
                    boxShadow: [
                      BoxShadow(
                          color: DesignTokens.primaryGold.withValues(alpha: 0.3),
                          blurRadius: 20,
                          spreadRadius: 2)
                    ],
                  ),
                  child: ClipOval(
                    child: imageUrl.isNotEmpty
                        ? SmartCachedImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => const Center(
                                child: CircularProgressIndicator(
                                    color: Colors.amber)),
                            errorWidget: (_, __, ___) => const Icon(
                                Icons.broken_image,
                                color: Colors.white24,
                                size: 50),
                          )
                        : const Icon(Icons.person,
                            color: Colors.white24, size: 50),
                  ),
                ),
              const SizedBox(height: 8),
              const Text('هكذا ستظهر على صورتك الشخصية',
                  style: TextStyle(color: Colors.white38, fontSize: 11)),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: RoyalButton(
                  height: 46,
                  fontSize: 14,
                  onPressed: isOwned
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _purchaseProfileGif(doc, kind);
                        },
                  label: isOwned ? 'مملوك ✅' : 'شراء الزخرفة',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _purchaseProfileGif(
      QueryDocumentSnapshot doc, String kind) async {
    try {
      await _functions.httpsCallable('purchaseCatalogItem').call({
        'collection': 'profile_gifs',
        'itemId': doc.id,
        'currency': 'points',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم الشراء — جهّزها من صفحة مظهري ✨'),
            backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        showPurchaseError(context, e, fallback: 'خطأ في الشراء');
      }
    }
  }

  Widget _buildBadgesSection(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _stableStream(
            'badges',
            () => _db
                .collection('badges_templates')
                .orderBy('createdAt', descending: true)
                .snapshots()),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.amber));
          }
          if (snapshot.hasError) {
            return _buildErrorState();
          }
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return _buildEmptyState('لا توجد أوسمة متاحة حالياً');
          }
          final dynamicBadges = docs
              .map((d) => MapEntry(d.id, d.data() as Map<String, dynamic>))
              .toList();
          return StableStreamBuilder<QuerySnapshot>(
            stream: userData == null ? null : _inventoryStream(userData.uid),
            builder: (context, invSnapshot) {
              final ownedIcons = <String>{};
              for (final d in invSnapshot.data?.docs ?? []) {
                final ic =
                    (d.data() as Map<String, dynamic>)['icon'];
                if (ic is String && ic.isNotEmpty) ownedIcons.add(ic);
              }
              return GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        childAspectRatio: 0.8,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8),
                itemCount: dynamicBadges.length,
                itemBuilder: (context, index) => _buildBadgeStoreCard(
                    dynamicBadges[index].key,
                    dynamicBadges[index].value,
                    userData,
                    ownedIcons.contains(dynamicBadges[index].value['icon'] ??
                        '')),
              );
            },
          );
        });
  }

  Widget _buildBadgeStoreCard(String docId, Map<String, dynamic> data,
      UserModel? userData, bool isOwned) {
    int price = data['price'] ?? 0;
    final bool isImage = data['isImage'] ?? false;
    final String iconData = data['icon'] ?? '';

    {
      return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: isOwned
                      ? Colors.green.withValues(alpha: 0.2)
                      : Colors.amber.withValues(alpha: 0.1))),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: Center(
                  child: isImage
                      ? (iconData.isNotEmpty &&
                              Uri.tryParse(iconData)?.host.isNotEmpty == true
                          ? EffectsStoreMedia(
                              effectId: data['effectId']?.toString() ?? docId,
                              effectVersion:
                                  (data['effectVersion'] as num?)?.toInt(),
                              kind: 'badge',
                              fallbackImageUrl: iconData,
                              width: 28,
                              height: 28,
                              fit: BoxFit.contain,
                              placeholder: const CircularProgressIndicator(
                                  strokeWidth: 1.5),
                              errorWidget: const Icon(Icons.error,
                                  color: Colors.red, size: 20),
                            )
                          : const Icon(Icons.broken_image,
                              color: Colors.white24, size: 20))
                      : Text(iconData,
                          style: const TextStyle(fontSize: 20),
                          overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(height: 3),
              Text(data['name'] ?? 'وسام',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.bold)),
              Text('$price كوينز',
                  style: const TextStyle(
                      color: Colors.amber,
                      fontSize: 7,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              ElevatedButton(
                onPressed: isOwned
                    ? null
                    : () => _showBadgePreviewDialog(docId, data, userData),
                style: ElevatedButton.styleFrom(
                    backgroundColor: isOwned
                        ? Colors.grey.withValues(alpha: 0.1)
                        : Colors.amber.withValues(alpha: 0.1),
                    minimumSize: const Size(double.infinity, 20),
                    padding: EdgeInsets.zero),
                child: Text(isOwned ? 'تملكه ✅' : 'عرض',
                    style: TextStyle(
                        fontSize: 7,
                        color: isOwned ? Colors.white38 : Colors.amber)),
              ),
            ],
          ),
        );
    }
  }

  void _showBadgePreviewDialog(
      String docId, Map<String, dynamic> data, UserModel? userData) {
    int price = data['price'] ?? 0;
    final bool isImage = data['isImage'] ?? false;
    final String iconData = data['icon'] ?? '';
    String name = data['name'] ?? 'وسام';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.amber.withValues(alpha: 0.3))),
        title: Center(
          child: Text(name,
              style: const TextStyle(
                  color: Colors.amber,
                  fontWeight: FontWeight.bold,
                  fontSize: 18)),
        ),
        content: SizedBox(
          width: 300,
          height: 250,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: isImage
                  ? (iconData.isNotEmpty &&
                          Uri.tryParse(iconData)?.host.isNotEmpty == true
                      ? EffectsStoreMedia(
                          effectId: data['effectId']?.toString() ?? docId,
                          effectVersion:
                              (data['effectVersion'] as num?)?.toInt(),
                          kind: 'badge',
                          fallbackImageUrl: iconData,
                          width: 80,
                          height: 80,
                          fit: BoxFit.contain,
                          placeholder: const CircularProgressIndicator(
                              strokeWidth: 1.5),
                          errorWidget: const Icon(Icons.error,
                              color: Colors.red, size: 40),
                        )
                      : const Icon(Icons.broken_image,
                          color: Colors.white24, size: 40))
                  : Text(iconData,
                      style: const TextStyle(fontSize: 60),
                      overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _purchaseBadge(docId, data, userData);
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber.withValues(alpha: 0.2)),
            child: Text('شراء - $price كوينز',
                style: const TextStyle(color: Colors.amber)),
          ),
        ],
      ),
    );
  }

  void _purchaseBadge(
      String docId, Map<String, dynamic> data, UserModel? user) async {
    if (user == null) return;
    int price = data['price'] ?? 0;
    if (user.stars < price) {
      showInsufficientFundsSheet(context);
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('اقتناء وسام', style: TextStyle(color: Colors.white)),
        content:
            Text('هل تريد شراء شارة (${data['name']}) مقابل $price كوينز؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await _functions.httpsCallable('purchaseStoreItem').call({
                    'type': 'badge',
                    'itemId': docId,
                  });
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('تم شراء الشارة بنجاح ✨'),
                        backgroundColor: Colors.green));
                  }
                } catch (e) {
                  if (mounted) {
                    showPurchaseError(context, e, fallback: 'حدث خطأ');
                  }
                }
              },
              child: const Text('شراء', style: TextStyle(color: Colors.amber))),
        ],
      ),
    );
  }

  Widget _buildDynamicEntryEffectsGrid(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _stableStream(
            'entryEffects',
            () => _db
                .collection('entry_effects')
                .where('isActive', isEqualTo: true)
                .snapshots()),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.amber));
          }
          if (snapshot.hasError) {
            return _buildErrorState();
          }
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return _buildEmptyState('لا توجد تأثيرات دخول حالياً');
          }
          return GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 0.8,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              return _buildEntryEffectStoreCard(docs[index].id, data, userData);
            },
          );
        });
  }

  Widget _buildEntryEffectStoreCard(
      String docId, Map<String, dynamic> data, UserModel? userData) {
    int price = data['price'] ?? 0;
    final String url = (data['lottieUrl'] ??
            data['imageUrl'] ??
            data['videoUrl'] ??
            data['effectUrl'] ??
            '')
        .toString();
    final bool isLottie = url.contains('.json');

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purpleAccent.withValues(alpha: 0.2)),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
      ),
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(4),
              child: url.isNotEmpty
                  ? EffectsStoreMedia(
                      effectId: data['effectId']?.toString() ?? docId,
                      effectVersion:
                          (data['effectVersion'] as num?)?.toInt(),
                      kind: 'entry_effect',
                      lottieUrl: isLottie ? url : '',
                      fallbackImageUrl: url,
                      fit: BoxFit.contain,
                      animate: false,
                      waitForDownload: true,
                      placeholder: const Center(
                          child: CircularProgressIndicator(
                              strokeWidth: 1.5, color: Colors.amber)),
                      errorWidget: const Icon(Icons.broken_image,
                          color: Colors.white24, size: 24),
                    )
                  : const Icon(Icons.rocket_launch_rounded,
                      color: Colors.purpleAccent, size: 30),
            ),
          ),
          const SizedBox(height: 4),
          BodyText(data['name'] ?? 'تأثير دخول',
              fontSize: 10,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              fontWeight: DesignTokens.fontWeightBold),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.stars_rounded, color: Colors.amber, size: 10),
              const SizedBox(width: 2),
              CaptionText('$price',
                  fontSize: 8,
                  color: Colors.amber,
                  fontWeight: FontWeight.bold),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: RoyalButton(
              height: 24,
              onPressed: () =>
                  _showEntryEffectPreviewDialog(docId, data, userData),
              label: 'عرض',
              fontSize: 9,
              gradient: const [Colors.purple, Colors.deepPurpleAccent],
            ),
          ),
        ],
      ),
    );
  }

  void _showEntryEffectPreviewDialog(
      String docId, Map<String, dynamic> data, UserModel? userData) {
    int price = data['price'] ?? 0;
    final String url = (data['lottieUrl'] ??
            data['imageUrl'] ??
            data['videoUrl'] ??
            data['effectUrl'] ??
            '')
        .toString();
    final bool isLottie = url.contains('.json');
    String name = data['name'] ?? 'تأثير دخول';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side:
                BorderSide(color: Colors.purpleAccent.withValues(alpha: 0.3))),
        title: Center(
          child: Text(name,
              style: const TextStyle(
                  color: Colors.purpleAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 18)),
        ),
        content: SizedBox(
          width: 300,
          height: 250,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(4),
            child: url.isNotEmpty
                ? (isLottie
                    ? Lottie.network(url, fit: BoxFit.contain)
                    : (Uri.tryParse(url)?.host.isNotEmpty == true
                        ? SmartCachedImage(
                            imageUrl: url,
                            fit: BoxFit.contain,
                            placeholder: (c, u) => const Center(
                                child: CircularProgressIndicator(
                                    strokeWidth: 1.5, color: Colors.amber)),
                            errorWidget: (context, url, error) => const Icon(
                                Icons.broken_image,
                                color: Colors.white24,
                                size: 24),
                          )
                        : const Icon(Icons.broken_image,
                            color: Colors.white24, size: 30)))
                : const Icon(Icons.rocket_launch_rounded,
                    color: Colors.purpleAccent, size: 30),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white38)),
          ),
          RoyalButton(
            label: 'شراء - $price كوينز',
            onPressed: () {
              Navigator.pop(ctx);
              _purchaseEntryEffect(docId, data, userData);
            },
            gradient: const [Colors.purple, Colors.deepPurpleAccent],
          ),
        ],
      ),
    );
  }

  void _purchaseEntryEffect(
      String docId, Map<String, dynamic> data, UserModel? user) async {
    if (user == null) return;
    int price = data['price'] ?? 0;
    if (user.stars < price) {
      showInsufficientFundsSheet(context);
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('اقتناء مؤثر دخول',
            style: TextStyle(color: Colors.white)),
        content:
            Text('هل تريد شراء مؤثر (${data['name']}) مقابل $price كوينز؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await _functions.httpsCallable('purchaseStoreItem').call({
                    'type': 'entry_effect',
                    'itemId': docId,
                  });
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('تم شراء المؤثر بنجاح ✨'),
                        backgroundColor: Colors.green));
                  }
                } catch (e) {
                  if (mounted) {
                    showPurchaseError(context, e, fallback: 'حدث خطأ');
                  }
                }
              },
              child: const Text('شراء', style: TextStyle(color: Colors.amber))),
        ],
      ),
    );
  }

  Widget _buildDynamicVerificationGrid(UserModel? userData) {
    return StableStreamBuilder<QuerySnapshot>(
        stream: _stableStream(
            'verifications', () => _db.collection('verifications').snapshots()),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.amber));
          }
          if (snapshot.hasError) {
            return _buildErrorState();
          }
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return _buildEmptyState('لا توجد عروض توثيق حالياً');
          }
          final screenWidth = MediaQuery.of(context).size.width;
          final crossAxisCount = screenWidth > 600 ? 4 : 2;
          return GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                childAspectRatio: 0.75,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              return _buildVerificationStoreCard(
                  docs[index].id, data, userData);
            },
          );
        });
  }

  Widget _buildVerificationStoreCard(
      String docId, Map<String, dynamic> data, UserModel? userData) {
    String? hex = data['color'];
    Color badgeColor = Colors.amber;
    if (hex != null && hex.isNotEmpty) {
      try {
        String cleanHex = hex.replaceAll('#', '');
        if (cleanHex.length == 6) cleanHex = 'FF$cleanHex';
        badgeColor = Color(int.parse('0x$cleanHex'));
      } catch (_) {}
    }
    bool isOwned = userData?.verificationColor == data['color'];
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: badgeColor.withValues(alpha: 0.3))),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified, color: badgeColor, size: 30),
          const SizedBox(height: 4),
          Text(data['name'] ?? 'توثيق',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold)),
          Text('${data['price']} كوينز',
              style: TextStyle(
                  color: badgeColor, fontSize: 8, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          ElevatedButton(
              onPressed: isOwned
                  ? null
                  : () => _purchaseVerification(docId, data, userData),
              style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isOwned ? Colors.grey : badgeColor.withValues(alpha: 0.2),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 24),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              child: Text(isOwned ? 'مفعل ✅' : 'شراء',
                  style: const TextStyle(
                      fontSize: 9, fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }

  void _purchaseVerification(
      String docId, Map<String, dynamic> data, UserModel? user) async {
    if (user == null) return;
    int price = (data['price'] ?? 0).toInt();
    if (user.stars < price) {
      showInsufficientFundsSheet(context);
      return;
    }
    try {
      await _functions
          .httpsCallable('purchaseVerification')
          .call({'verificationId': docId});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم شراء التوثيق بنجاح ✅'),
            backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        showPurchaseError(context, e, fallback: 'حدث خطأ');
      }
    }
  }

  Widget _buildDynamicSpecialIdGrid(UserModel? userData) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0E5E4E),
      ),
      child: SingleChildScrollView(
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: ShelvesPainter(),
              ),
            ),
            Column(
              children: [
                _buildUserAccountCard(userData),
                _buildPremiumTabs(),
                StableStreamBuilder<QuerySnapshot>(
                    stream: _stableStream(
                        'specialIds:${_idCategories[_idCategoryTabController.index]}',
                        () => _db
                            .collection('special_ids')
                            .where('showInStore', isEqualTo: true)
                            .where('isSold', isEqualTo: false)
                            .where('category',
                                isEqualTo:
                                    _idCategories[_idCategoryTabController.index])
                            .snapshots()),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                            child: Padding(
                          padding: EdgeInsets.all(40.0),
                          child: CircularProgressIndicator(
                              color: Color(0xFF00E5FF)),
                        ));
                      }
                      if (snapshot.hasError) {
                        return _buildErrorState();
                      }
                      final docs = snapshot.data?.docs ?? [];
                      if (docs.isEmpty) {
                        return _buildEmptyState(
                            'لا توجد أرقام مميزة في هذه الفئة حالياً');
                      }
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 20),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                childAspectRatio: 1.6,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 35),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final data =
                              docs[index].data() as Map<String, dynamic>;
                          return _buildPremiumIdCard(
                              docs[index].id, data, userData, index);
                        },
                      );
                    }),
                const SizedBox(height: 100),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserAccountCard(UserModel? userData) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            DesignTokens.primaryEmerald.withValues(alpha: 0.3),
            DesignTokens.primaryEmeraldDark.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: DesignTokens.primaryEmerald.withValues(alpha: 0.5),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: DesignTokens.primaryEmerald.withValues(alpha: 0.3),
            blurRadius: 20,
            spreadRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: DesignTokens.primaryGold, width: 3),
              boxShadow: [
                BoxShadow(
                  color: DesignTokens.primaryGold.withValues(alpha: 0.4),
                  blurRadius: 15,
                  spreadRadius: 0,
                ),
              ],
                                  ),
            child: ClipOval(
              child: userData?.profilePic != null &&
                      userData!.profilePic.isNotEmpty
                  ? SmartCachedImage(
                      imageUrl: userData.profilePic,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: DesignTokens.primaryGold,
                        ),
                      ),
                      errorWidget: (context, url, error) => const Icon(
                          Icons.person,
                          color: Colors.white,
                          size: 30),
                    )
                  : const Icon(Icons.person, color: Colors.white, size: 30),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('معرفك الحالي',
                    style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontFamily: DesignTokens.primaryFont)),
                const SizedBox(height: 4),
                Text(
                  userData?.royalId ?? '---',
                  style: const TextStyle(
                    color: DesignTokens.primaryGold,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont,
                    shadows: [
                      Shadow(color: DesignTokens.primaryGold, blurRadius: 10)
                    ],
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () {
              if (userData?.royalId != null) {
                Clipboard.setData(ClipboardData(text: userData!.royalId));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم نسخ المعرف بنجاح ✨'),
                    backgroundColor: DesignTokens.primaryEmerald,
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [
                  DesignTokens.primaryGold,
                  DesignTokens.primaryGoldLight
                ]),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: DesignTokens.primaryGold.withValues(alpha: 0.4),
                    blurRadius: 10,
                    spreadRadius: 0,
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Icon(Icons.copy, color: Colors.black, size: 18),
                  SizedBox(width: 6),
                  Text('نسخ',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        fontFamily: DesignTokens.primaryFont,
                      )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumTabs() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TabBar(
        controller: _idCategoryTabController,
        isScrollable: true,
        indicator: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF00E5FF), Color(0xFF00B8D4)]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.4),
              blurRadius: 15,
              spreadRadius: 0,
            ),
          ],
        ),
        labelColor: Colors.black,
        unselectedLabelColor: Colors.white.withValues(alpha: 0.6),
        labelStyle: const TextStyle(
          fontFamily: DesignTokens.primaryFont,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: DesignTokens.primaryFont,
          fontWeight: FontWeight.normal,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        labelPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        tabs: _idCategories.map((cat) => Tab(text: cat)).toList(),
      ),
    );
  }

  Widget _buildPremiumIdCard(
      String docId, Map<String, dynamic> data, UserModel? userData, int index) {
    final royalId = data['royalId'] ?? data['value'] ?? '---';
    final category = data['category'] ?? 'شائع';
    final price = data['price'] ?? 0;
    final currencyType = data['currencyType'] ?? 'stars';
    final currency =
        (currencyType == 'gems' || currencyType == 'points') ? 'points' : 'stars';

    final rarityColors = _getRarityColors(category);

    return GestureDetector(
      onTap: () => _showPremiumPurchaseDialog(docId, data, userData),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: rarityColors['border'] as Color,
            width: (category == 'ملكي' || category == 'ملحمي') ? 2 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: rarityColors['gradient'] as List<Color>,
                ),
              ),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0.2,
                child: CustomPaint(
                  painter: RadialBurstPainter(),
                ),
              ),
            ),
            Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            royalId,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              fontFamily: DesignTokens.primaryFont,
                              shadows: [
                                Shadow(
                                  color: Colors.black38,
                                  offset: Offset(0, 2),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _buildIDCircleIcon(rarityColors['iconColor'] as Color),
                      ],
                    ),
                  ),
                ),
                Container(
                  height: 24,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$price',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        currency == 'points'
                            ? Icons.diamond
                            : Icons.stars_rounded,
                        color: currency == 'points'
                            ? const Color(0xFF00E5FF)
                            : DesignTokens.primaryGold,
                        size: 12,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIDCircleIcon(Color color) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.8), width: 1.5),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.3),
            color.withValues(alpha: 0.7),
          ],
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Image.asset(
          'assets/id.n/id.gif',
          width: 24,
          height: 24,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildRoomIdCircleIcon(
      Map<String, dynamic> data, Map<String, dynamic> rarityColors) {
    final imageUrl = (data['imageUrl'] ?? '').toString().trim();
    if (imageUrl.isEmpty) {
      return _buildIDCircleIcon(rarityColors['iconColor'] as Color);
    }
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.8), width: 1.5),
        color: (rarityColors['iconColor'] as Color).withValues(alpha: 0.3),
      ),
      child: ClipOval(
        child: SmartCachedImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          placeholder: (_, __) => const SizedBox.shrink(),
          errorWidget: (_, __, ___) => Center(
            child: Image.asset('assets/id.n/id.gif',
                width: 24, height: 24, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> _getRarityColors(String category) {
    switch (category) {
      case 'مقترح':
        return {
          'gradient': [const Color(0xFF00E5FF), const Color(0xFF00B8D4)],
          'border': Colors.white.withValues(alpha: 0.4),
          'iconColor': const Color(0xFF00B8D4),
          'glow': const Color(0xFF00E5FF),
        };
      case 'الأفضل':
        return {
          'gradient': [const Color(0xFFFFA726), const Color(0xFFF57C00)],
          'border': Colors.white.withValues(alpha: 0.4),
          'iconColor': const Color(0xFFF57C00),
          'glow': const Color(0xFFFB8C00),
        };
      case 'شائع':
        return {
          'gradient': [const Color(0xFF6EC6FF), const Color(0xFF2196F3)],
          'border': Colors.white.withValues(alpha: 0.3),
          'iconColor': const Color(0xFF2196F3),
          'glow': const Color(0xFF2196F3),
        };
      case 'نادر':
        return {
          'gradient': [const Color(0xFFB67DFF), const Color(0xFF8B44FF)],
          'border': Colors.white.withValues(alpha: 0.3),
          'iconColor': const Color(0xFF8B44FF),
          'glow': const Color(0xFF9C27B0),
        };
      case 'ملحمي':
        return {
          'gradient': [const Color(0xFFFF8EC7), const Color(0xFFFF4081)],
          'border': const Color(0xFFFFD700).withValues(alpha: 0.8),
          'iconColor': const Color(0xFFFF4081),
          'glow': const Color(0xFFE91E63),
        };
      case 'أسطوري':
        return {
          'gradient': [const Color(0xFFFFD700), const Color(0xFFFFA000)],
          'border': Colors.white.withValues(alpha: 0.5),
          'iconColor': const Color(0xFFFFA000),
          'glow': const Color(0xFFFFD700),
        };
      case 'ملكي':
        return {
          'gradient': [const Color(0xFFF44336), const Color(0xFFD32F2F)],
          'border': const Color(0xFFFFD700),
          'iconColor': const Color(0xFFD32F2F),
          'glow': const Color(0xFFFFD700),
        };
      default:
        return {
          'gradient': [const Color(0xFF6EC6FF), const Color(0xFF2196F3)],
          'border': Colors.white.withValues(alpha: 0.3),
          'iconColor': const Color(0xFF2196F3),
          'glow': Colors.blue,
        };
    }
  }

  void _showPremiumPurchaseDialog(
      String docId, Map<String, dynamic> data, UserModel? userData) {
    final royalId = data['royalId'] ?? data['value'] ?? '---';
    final price = data['price'] ?? 0;
    final currencyType = data['currencyType'] ?? 'stars';
    final currency =
        (currencyType == 'gems' || currencyType == 'points') ? 'points' : 'stars';
    final category = data['category'] ?? 'شائع';

    final currencyIcon = currency == 'points'
        ? Icons.diamond
        : Icons.stars_rounded;
    final currencyName = currency == 'points' ? 'جوهرة' : 'كوينز';
    final userBalance = currency == 'points'
        ? (userData?.points ?? 0)
        : (userData?.stars ?? 0);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0A2F2A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: DesignTokens.primaryGold.withValues(alpha: 0.3), width: 2),
        ),
        title: const Row(
          children: [
            Icon(Icons.shopping_bag, color: DesignTokens.primaryGold, size: 28),
            SizedBox(width: 12),
            Text('تأكيد الشراء',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors:
                        _getRarityColors(category)['gradient'] as List<Color>),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(royalId,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        fontFamily: DesignTokens.primaryFont,
                        shadows: [Shadow(color: Colors.black, blurRadius: 10)],
                      )),
                  const SizedBox(height: 8),
                  Text(category,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontFamily: DesignTokens.primaryFont)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(currencyIcon, color: DesignTokens.primaryGold, size: 24),
                const SizedBox(width: 8),
                Text('$price $currencyName',
                    style: const TextStyle(
                      color: DesignTokens.primaryGold,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      fontFamily: DesignTokens.primaryFont,
                    )),
              ],
            ),
            const SizedBox(height: 12),
            Text('رصيدك الحالي: $userBalance $currencyName',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 14,
                    fontFamily: DesignTokens.primaryFont)),
            if (userBalance < price)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('⚠️ رصيدك غير كافٍ',
                    style: TextStyle(
                      color: Colors.red.withValues(alpha: 0.8),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      fontFamily: DesignTokens.primaryFont,
                    )),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء',
                style: TextStyle(
                    color: Colors.white70,
                    fontFamily: DesignTokens.primaryFont)),
          ),
          ElevatedButton(
            onPressed: userBalance >= price
                ? () {
                    Navigator.pop(ctx);
                    _handlePurchaseId(docId, price, currency, userData);
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: DesignTokens.primaryGold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('شراء الآن',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont)),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePurchaseId(
      String docId, int price, String currency, UserModel? user) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final scaffold = ScaffoldMessenger.of(context);

    if (user == null || currentUser == null) {
      if (mounted) {
        scaffold.showSnackBar(const SnackBar(
            content: Text('يجب تسجيل الدخول أولاً لإتمام عملية الشراء')));
      }
      return;
    }

    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(color: DesignTokens.primaryGold),
        ),
      );
    }

    try {
      // الشراء يتم عبر Cloud Function — تحقق ذري من الرصيد وحالة المعرف
      await _functions.httpsCallable('purchaseRoyalId').call({
        'specialIdDocId': docId,
      });

      if (mounted) Navigator.of(context, rootNavigator: true).pop();

      if (mounted) {
        scaffold.showSnackBar(const SnackBar(
            content: Text('تم شراء المعرف بنجاح ✅'),
            backgroundColor: Colors.green));
      }
      return;
    } catch (e) {
      if (mounted) {
        if (Navigator.canPop(context)) {
          Navigator.of(context, rootNavigator: true).pop();
        }
        scaffold.showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
      }
    }
  }

  // ---------- تبويب "ايديات الغرف" — منفصل عن الأرقام المميزة ----------

  Widget _buildDynamicRoomIdGrid(UserModel? userData) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0E5E4E),
      ),
      child: SingleChildScrollView(
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: ShelvesPainter(),
              ),
            ),
            Column(
              children: [
                _buildRoomIdsHeader(userData),
                _buildRoomIdPremiumTabs(),
                StableStreamBuilder<QuerySnapshot>(
                    stream: _stableStream(
                        'roomIds:${_idCategories[_roomIdCategoryTabController.index]}',
                        () => _db
                            .collection('room_ids')
                            .where('showInStore', isEqualTo: true)
                            .where('isSold', isEqualTo: false)
                            .where('category',
                                isEqualTo:
                                    _idCategories[_roomIdCategoryTabController.index])
                            .snapshots()),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                            child: Padding(
                          padding: EdgeInsets.all(40.0),
                          child: CircularProgressIndicator(
                              color: Color(0xFF00E5FF)),
                        ));
                      }
                      if (snapshot.hasError) {
                        return _buildErrorState();
                      }
                      final docs = snapshot.data?.docs ?? [];
                      if (docs.isEmpty) {
                        return _buildEmptyState(
                            'لا توجد معرفات غرف في هذه الفئة حالياً');
                      }
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 20),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                childAspectRatio: 1.6,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 35),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final data =
                              docs[index].data() as Map<String, dynamic>;
                          return _buildRoomIdCard(
                              docs[index].id, data, userData, index);
                        },
                      );
                    }),
                const SizedBox(height: 100),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomIdsHeader(UserModel? userData) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            DesignTokens.primaryEmerald.withValues(alpha: 0.3),
            DesignTokens.primaryEmeraldDark.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: DesignTokens.primaryEmerald.withValues(alpha: 0.5),
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: DesignTokens.primaryGold, width: 3),
            ),
            child: ClipOval(
              child: userData == null
                  ? const Icon(Icons.person_rounded,
                      color: DesignTokens.primaryGold, size: 28)
                  : StableStreamBuilder<QuerySnapshot>(
                      stream: _stableStream(
                        'ownedRoomImage:${userData.uid}',
                        () => _db
                            .collection('rooms')
                            .where('ownerId', isEqualTo: userData.uid)
                            .limit(1)
                            .snapshots(),
                      ),
                      builder: (context, snapshot) {
                        String imageUrl = '';
                        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                          final room = snapshot.data!.docs.first.data()
                              as Map<String, dynamic>?;
                          imageUrl = (room?['roomImage'] ?? room?['image'] ?? '')
                              .toString()
                              .trim();
                        }

                        if (imageUrl.isEmpty) {
                          imageUrl = userData.profilePic.trim();
                        }

                        if (imageUrl.isEmpty) {
                          return const Icon(Icons.person_rounded,
                              color: DesignTokens.primaryGold, size: 28);
                        }

                        return SmartCachedImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          width: 56,
                          height: 56,
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.person_rounded,
                            color: DesignTokens.primaryGold,
                            size: 28,
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ايديات الغرف',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: DesignTokens.primaryFont)),
                const SizedBox(height: 4),
                Text(
                  'اشترِ معرفاً قصراً مخصصاً لأي صيغة (8/6/1 رموز) واستبدل به معرف أي غرفة تملكها من معلومات الغرفة',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 12,
                      fontFamily: DesignTokens.primaryFont),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomIdPremiumTabs() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TabBar(
        controller: _roomIdCategoryTabController,
        isScrollable: true,
        indicator: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF00E5FF), Color(0xFF00B8D4)]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.4),
              blurRadius: 15,
              spreadRadius: 0,
            ),
          ],
        ),
        labelColor: Colors.black,
        unselectedLabelColor: Colors.white.withValues(alpha: 0.6),
        labelStyle: const TextStyle(
          fontFamily: DesignTokens.primaryFont,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: DesignTokens.primaryFont,
          fontWeight: FontWeight.normal,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        labelPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        tabs: _idCategories.map((cat) => Tab(text: cat)).toList(),
      ),
    );
  }

  Widget _buildRoomIdCard(
      String docId, Map<String, dynamic> data, UserModel? userData, int index) {
    final value = (data['value'] ?? data['roomId'] ?? '---').toString();
    final category = data['category'] ?? 'شائع';
    final price = data['price'] ?? 0;
    final currencyType = data['currencyType'] ?? 'stars';
    final currency =
        (currencyType == 'gems' || currencyType == 'points') ? 'points' : 'stars';

    final rarityColors = _getRarityColors(category.toString());

    return GestureDetector(
      onTap: () => _showRoomIdPurchaseDialog(docId, data, userData),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: rarityColors['border'] as Color,
            width: (category == 'ملكي' || category == 'ملحمي') ? 2 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: rarityColors['gradient'] as List<Color>,
                ),
              ),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0.2,
                child: CustomPaint(
                  painter: RadialBurstPainter(),
                ),
              ),
            ),
            Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            value,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              fontFamily: DesignTokens.primaryFont,
                              shadows: [
                                Shadow(
                                  color: Colors.black38,
                                  offset: Offset(0, 2),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _buildRoomIdCircleIcon(data, rarityColors),
                      ],
                    ),
                  ),
                ),
                Container(
                  height: 24,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$price',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        currency == 'points'
                            ? Icons.diamond
                            : Icons.stars_rounded,
                        color: currency == 'points'
                            ? const Color(0xFF00E5FF)
                            : DesignTokens.primaryGold,
                        size: 12,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showRoomIdPurchaseDialog(
      String docId, Map<String, dynamic> data, UserModel? userData) {
    final value = (data['value'] ?? data['roomId'] ?? '---').toString();
    final price = data['price'] ?? 0;
    final currencyType = data['currencyType'] ?? 'stars';
    final currency =
        (currencyType == 'gems' || currencyType == 'points') ? 'points' : 'stars';
    final category = data['category'] ?? 'شائع';

    final currencyIcon =
        currency == 'points' ? Icons.diamond : Icons.stars_rounded;
    final currencyName = currency == 'points' ? 'جوهرة' : 'كوينز';
    final userBalance = currency == 'points'
        ? (userData?.points ?? 0)
        : (userData?.stars ?? 0);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0A2F2A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: DesignTokens.primaryGold.withValues(alpha: 0.3), width: 2),
        ),
        title: const Row(
          children: [
            Icon(Icons.meeting_room, color: DesignTokens.primaryGold, size: 28),
            SizedBox(width: 12),
            Text('تأكيد شراء معرف الغرفة',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: _getRarityColors(category)['gradient'] as List<Color>),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(value,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        fontFamily: DesignTokens.primaryFont,
                        shadows: [Shadow(color: Colors.black, blurRadius: 10)],
                      )),
                  const SizedBox(height: 8),
                  const Text('معرف غرفة مخصص',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontFamily: DesignTokens.primaryFont)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'بعد الشراء يمكنك تعيينه على أي غرفة تملكها من معلومات الغرفة',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  fontFamily: DesignTokens.primaryFont),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(currencyIcon, color: DesignTokens.primaryGold, size: 24),
                const SizedBox(width: 8),
                Text('$price $currencyName',
                    style: const TextStyle(
                      color: DesignTokens.primaryGold,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      fontFamily: DesignTokens.primaryFont,
                    )),
              ],
            ),
            const SizedBox(height: 12),
            Text('رصيدك الحالي: $userBalance $currencyName',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 14,
                    fontFamily: DesignTokens.primaryFont)),
            if (userBalance < price)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('⚠️ رصيدك غير كافٍ',
                    style: TextStyle(
                      color: Colors.red.withValues(alpha: 0.8),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      fontFamily: DesignTokens.primaryFont,
                    )),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء',
                style: TextStyle(
                    color: Colors.white70,
                    fontFamily: DesignTokens.primaryFont)),
          ),
          ElevatedButton(
            onPressed: userBalance >= price
                ? () {
                    Navigator.pop(ctx);
                    _handlePurchaseRoomId(docId);
                  }
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: DesignTokens.primaryGold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('شراء الآن',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont)),
          ),
        ],
      ),
    );
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0A2F2A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: DesignTokens.primaryGold.withValues(alpha: 0.3), width: 2),
        ),
        title: const Row(
          children: [
            Icon(Icons.help_outline, color: DesignTokens.primaryGold, size: 28),
            SizedBox(width: 12),
            Text('مساعدة',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont)),
          ],
        ),
        content: const Text(
          'اختر المعرف المميز الذي يناسبك من المتجر. يمكنك البحث عن معرف معين أو تصفح حسب الفئة. بعد الشراء، سيتم تحديث معرفك تلقائياً.',
          style: TextStyle(
              color: Colors.white70, fontFamily: DesignTokens.primaryFont),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً',
                style: TextStyle(
                    color: DesignTokens.primaryGold,
                    fontFamily: DesignTokens.primaryFont)),
          ),
        ],
      ),
    );
  }

  void _showRankingsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0A2F2A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: DesignTokens.primaryGold.withValues(alpha: 0.3), width: 2),
        ),
        title: const Row(
          children: [
            Icon(Icons.emoji_events, color: DesignTokens.primaryGold, size: 28),
            SizedBox(width: 12),
            Text('الترتيب',
                style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontFamily: DesignTokens.primaryFont)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: StableStreamBuilder<QuerySnapshot>(
            stream: _stableStream(
                'specialIdsSold',
                () => _db
                    .collection('special_ids')
                    .where('isSold', isEqualTo: true)
                    .orderBy('soldAt', descending: true)
                    .snapshots()),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(
                      color: DesignTokens.primaryGold),
                );
              }
              if (snapshot.hasError) {
                return const Center(
                  child: Text('حدث خطأ في تحميل البيانات',
                      style: TextStyle(color: Colors.white70)),
                );
              }
              final docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) {
                return const Center(
                  child: Text('لا يوجد مستخدمين حصلوا على أرقام مميزة بعد',
                      style: TextStyle(color: Colors.white70)),
                );
              }
              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final royalId = data['royalId'] ?? data['value'] ?? '---';
                  final soldTo =
                      (data['soldTo'] ?? data['userId'] ?? '').toString();
                  if (soldTo.trim().isEmpty) {
                    return const SizedBox.shrink();
                  }
                  final category = data['category'] ?? 'عام';

                  return FutureBuilder<DocumentSnapshot>(
                    future: _db.collection('users').doc(soldTo).get(),
                    builder: (context, userSnapshot) {
                      if (!userSnapshot.hasData) {
                        return const SizedBox();
                      }
                      final userData = userSnapshot.data;
                      if (userData == null || !userData.exists) {
                        return const SizedBox();
                      }
                      final userName = userData['name'] ?? 'مستخدم';
                      final userProfilePic = userData['profilePic'] ?? '';

                      return Card(
                        color: Colors.white.withValues(alpha: 0.05),
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundImage: userProfilePic.isNotEmpty
                                ? NetworkImage(userProfilePic)
                                : null,
                            child: userProfilePic.isEmpty
                                ? const Icon(Icons.person,
                                    color: Colors.white38)
                                : null,
                          ),
                          title: Text(
                            userName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الرقم: $royalId',
                                style: const TextStyle(
                                  color: DesignTokens.primaryGold,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                'الفئة: $category',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          trailing: Text(
                            '#${index + 1}',
                            style: TextStyle(
                              color: index < 3
                                  ? DesignTokens.primaryGold
                                  : Colors.white70,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق',
                style: TextStyle(
                    color: DesignTokens.primaryGold,
                    fontFamily: DesignTokens.primaryFont)),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePurchaseRoomId(
      String docId) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final scaffold = ScaffoldMessenger.of(context);

    if (currentUser == null) {
      scaffold.showSnackBar(const SnackBar(
          content: Text('يجب تسجيل الدخول أولاً لإتمام عملية الشراء')));
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: DesignTokens.primaryGold),
      ),
    );

    try {
      await _functions.httpsCallable('purchaseRoomId').call({
        'roomIdDocId': docId,
      });

      if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      scaffold.showSnackBar(const SnackBar(
          content: Text(
              'تم شراء معرف الغرفة بنجاح ✅ — يمكنك تعيينه من معلومات الغرفة'),
          backgroundColor: Colors.green));
    } catch (e) {
      if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      final message = e.toString().replaceFirst(RegExp(r'^\[firebase_functions/[^]]+\]\s*'), '');
      scaffold.showSnackBar(SnackBar(
          content: Text(message), backgroundColor: Colors.red));
    }
  }

  Widget _buildRoyalSliverAppBar(UserModel? user) {
    return SliverAppBar(
      expandedHeight: 180.0,
      pinned: true,
      backgroundColor: DesignTokens.backgroundDarkMedium,
      actions: [
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 12),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => _showHelpDialog(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 1,
                    ),
                  ),
                  child: const Icon(Icons.help_outline,
                      color: Colors.white, size: 20),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _showRankingsDialog(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: DesignTokens.primaryGold.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: const Icon(Icons.emoji_events,
                      color: DesignTokens.primaryGold, size: 20),
                ),
              ),
            ],
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                DesignTokens.backgroundDarkMedium,
                DesignTokens.backgroundDarkDeep
              ])),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(height: 40),
            const Icon(Icons.shopping_bag,
                color: DesignTokens.primaryRuby, size: 35),
            const HeadingText('المتجر الملكي المطور',
                fontSize: DesignTokens.fontSizeXl2),
            const SizedBox(height: DesignTokens.spacingMd),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _buildGlassBalance(user?.points.toString() ?? '0', Icons.diamond,
                  DesignTokens.primarySapphireLight),
              const SizedBox(width: DesignTokens.spacingSm),
              _buildGlassBalance(user?.stars.toString() ?? '0', Icons.stars,
                  DesignTokens.primaryGold),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _buildGlassBalance(String amount, IconData icon, Color color) {
    return Container(
        padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spacingMd,
            vertical: DesignTokens.spacingXs),
        decoration: BoxDecoration(
            color: DesignTokens.neutralWhite.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(DesignTokens.borderRadiusFull),
            border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Row(children: [
          Icon(icon, color: color, size: DesignTokens.iconSizeXs),
          const SizedBox(width: DesignTokens.spacingSm),
          BodyText(amount,
              fontWeight: DesignTokens.fontWeightBold,
              fontSize: DesignTokens.fontSizeSm,
              color: DesignTokens.neutralWhite),
        ]));
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline,
              color: DesignTokens.primaryRuby, size: 40),
          const SizedBox(height: 10),
          const BodyText('حدث خطأ في تحميل البيانات',
              color: DesignTokens.neutralGray500),
          TextButton(
              onPressed: () => setState(() {}),
              child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.inventory_2_outlined,
              color: DesignTokens.neutralGray700, size: 40),
          const SizedBox(height: 10),
          BodyText(message, color: DesignTokens.neutralGray500),
        ],
      ),
    );
  }

  String _formatNumber(dynamic n) {
    if (n == null) return "0";
    final num number = n is num ? n : (num.tryParse(n.toString()) ?? 0);
    if (number >= 1000000) return "${(number / 1000000).toStringAsFixed(1)}M";
    if (number >= 1000) return "${(number / 1000).toStringAsFixed(1)}K";
    return number.toString();
  }

  Widget _buildRoomPinningSection(UserModel? userData) {
    if (userData == null) return const SizedBox.shrink();

    final List<Map<String, dynamic>> pinPackages = [
      {
        'id': 'pin_1d',
        'title': 'تثبيت يوم واحد',
        'duration': 1,
        'price': 10000,
        'gradient': [const Color(0xFF642B73), const Color(0xFFC6426E)]
      },
      {
        'id': 'pin_3d',
        'title': 'تثبيت 3 أيام',
        'duration': 3,
        'price': 15000,
        'gradient': [const Color(0xFF000428), const Color(0xFF004e92)]
      },
      {
        'id': 'pin_7d',
        'title': 'تثبيت أسبوع',
        'duration:': 7,
        'price': 250000,
        'gradient': [const Color(0xFF134E5E), const Color(0xFF71B280)]
      },
      {
        'id': 'pin_1m',
        'title': 'تثبيت شهر',
        'duration': 30,
        'price': 500000,
        'gradient': [const Color(0xFFFF512F), const Color(0xFFDD2476)]
      },
      {
        'id': 'pin_3m',
        'title': 'تثبيت 3 أشهر',
        'duration': 90,
        'price': 1000000,
        'gradient': [const Color(0xFF4776E6), const Color(0xFF8E54E9)]
      },
      {
        'id': 'pin_6m',
        'title': 'تثبيت 6 أشهر',
        'duration': 180,
        'price': 2000000,
        'gradient': [const Color(0xFFF09819), const Color(0xFFEDDE5D)]
      },
      {
        'id': 'pin_9m',
        'title': 'تثبيت 9 أشهر',
        'duration': 270,
        'price': 2500000,
        'gradient': [const Color(0xFF1D976C), const Color(0xFF93F9B9)]
      },
      {
        'id': 'pin_1y',
        'title': 'تثبيت سنة كاملة',
        'duration': 365,
        'price': 3000000,
        'gradient': [
          const Color(0xFF833ab4),
          const Color(0xFFfd1d1d),
          const Color(0xFFfcb045)
        ]
      },
    ];

    return StableStreamBuilder<QuerySnapshot>(
      stream: _stableStream(
          'rooms:${userData.uid}',
          () => _db
              .collection('rooms')
              .where('ownerId', isEqualTo: userData.uid)
              .snapshots()),
      builder: (context, snapshot) {
        final rooms = snapshot.data?.docs ?? [];
        return ListView(
          padding: const EdgeInsets.all(DesignTokens.spacingMd),
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 15),
              child: Column(
                children: [
                  Icon(Icons.push_pin_rounded,
                      color: DesignTokens.primaryGold, size: 40),
                  SizedBox(height: 10),
                  Text('خدمة التثبيت الملكي 👑',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  Text(
                      'ثبّت غرفتك في مقدمة "الغرف الشائعة" لتصل لآلاف المستخدمين',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
            if (rooms.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20.0),
                child: Center(
                    child: Text(
                        'يجب أن تملك غرفة واحدة على الأقل لاستخدام هذه الخدمة',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.3)))),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: StableStreamBuilder<QuerySnapshot>(
                  stream: _stableStream(
                      'pinOffers',
                      () => _db
                          .collection('pin_offers')
                          .where('isActive', isEqualTo: true)
                          .snapshots()),
                  builder: (context, offersSnap) {
                    final offers = offersSnap.data?.docs ?? [];
                    if (offers.isEmpty) {
                      // fallback to built-in packages
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.85,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: pinPackages.length,
                        itemBuilder: (context, index) {
                          final pkg = pinPackages[index];
                          return _buildPinPackageCard(pkg, rooms, userData);
                        },
                      );
                    }

                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 0.85,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                      ),
                      itemCount: offers.length,
                      itemBuilder: (context, index) {
                        final o = offers[index].data() as Map<String, dynamic>;
                        final pkg = {
                          'id': offers[index].id,
                          'title': o['title'] ?? 'عرض تثبيت',
                          'duration': o['durationDays'] ?? o['duration'] ?? 1,
                          'price': o['priceGems'] ??
                              o['price'] ??
                              o['priceGems'] ??
                              0,
                          'priceCoins': o['priceCoins'] ?? 0,
                          'imageUrl': o['imageUrl'] ?? '',
                          'gradient': pinPackages[index % pinPackages.length]
                              ['gradient'],
                        };
                        return _buildPinOfferCard(pkg, rooms, userData);
                      },
                    );
                  },
                ),
              )
            ],
            const SizedBox(height: 50),
          ],
        );
      },
    );
  }

  Widget _buildPinPackageCard(Map<String, dynamic> pkg,
      List<QueryDocumentSnapshot> rooms, UserModel userData) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: pkg['gradient'],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color:
                  (pkg['gradient'] as List<Color>).first.withValues(alpha: 0.3),
              blurRadius: 4,
              spreadRadius: 1)
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showPinRoomSelection(pkg, rooms, userData),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(6.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.flash_on_rounded,
                    color: Colors.white, size: 20),
                const SizedBox(height: 4),
                Text(pkg['title'],
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 10)),
                const SizedBox(height: 3),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.diamond,
                          color: Colors.cyanAccent, size: 10),
                      const SizedBox(width: 2),
                      Text(_formatNumber(pkg['price']),
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 8)),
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

  Widget _buildPinOfferCard(Map<String, dynamic> pkg,
      List<QueryDocumentSnapshot> rooms, UserModel userData) {
    final String title = pkg['title'] ?? 'عرض تثبيت';
    final int duration = (pkg['duration'] ?? pkg['durationDays'] ?? 1).toInt();
    final int gemsPrice = (pkg['price'] ?? pkg['priceGems'] ?? 0).toInt();
    final int coinsPrice = (pkg['priceCoins'] ?? 0).toInt();
    final String imageUrl = pkg['imageUrl'] ?? '';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors:
              (pkg['gradient'] as List<Color>?) ?? [Colors.blue, Colors.purple],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showPinRoomSelectionCustom(pkg, rooms, userData),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (imageUrl.isNotEmpty)
                  SizedBox(
                    height: 60,
                    child: SmartNetworkImage(imageUrl, fit: BoxFit.cover),
                  )
                else
                  const Icon(Icons.push_pin, color: Colors.white, size: 36),
                const SizedBox(height: 8),
                Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('$duration يوم',
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (gemsPrice > 0) ...[
                    const Icon(Icons.diamond, size: 12, color: Colors.cyan),
                    const SizedBox(width: 4),
                    Text(_formatNumber(gemsPrice),
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                  if (coinsPrice > 0) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.monetization_on,
                        size: 12, color: Colors.amber),
                    const SizedBox(width: 4),
                    Text(_formatNumber(coinsPrice),
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
                  ]
                ])
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPinRoomSelectionCustom(Map<String, dynamic> pkg,
      List<QueryDocumentSnapshot> rooms, UserModel userData) {
    // reuse existing selection sheet but adapt to support coins/gems
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F1B25),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('اختر الغرفة للتثبيت (${pkg['title']})',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: rooms.length,
                  itemBuilder: (context, index) {
                    final room = rooms[index].data() as Map<String, dynamic>;
                    final roomId = rooms[index].id;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage: NetworkImage(
                            room['roomImage'] ?? room['image'] ?? ''),
                      ),
                      title: Text(room['name'] ?? 'غرفة ملكية',
                          style: const TextStyle(color: Colors.white)),
                      subtitle: Text('مدة: ${pkg['duration']} يوم',
                          style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11)),
                      trailing: const Icon(Icons.chevron_left,
                          color: DesignTokens.primaryGold),
                      onTap: () {
                        Navigator.pop(context);
                        _confirmPinPurchaseCustom(
                            pkg, roomId, room['name'], userData);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmPinPurchaseCustom(Map<String, dynamic> pkg,
      String roomId, String roomName, UserModel userData) async {
    final int gemsPrice = (pkg['price'] ?? pkg['priceGems'] ?? 0).toInt();
    final int coinsPrice = (pkg['priceCoins'] ?? 0).toInt();

    // prefer coins if available and user has enough coins, otherwise gems
    final bool useCoins = userData.stars >= coinsPrice && coinsPrice > 0;
    final int cost = useCoins ? coinsPrice : gemsPrice;
    final String currency = useCoins ? 'coins' : 'gems';

    if (currency == 'gems' && userData.points < cost) {
      showInsufficientFundsSheet(context);
      return;
    }
    if (currency == 'coins' && userData.stars < cost) {
      showInsufficientFundsSheet(context);
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        title: const Text('تأكيد عملية التثبيت',
            style: TextStyle(color: Colors.white)),
        content: Text(
            'هل أنت متأكد من تثبيت غرفة "$roomName" لمدة ${pkg['duration']} يوم مقابل ${_formatNumber(cost)} ${currency == 'gems' ? 'جوهرة' : 'كوينز'}؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: DesignTokens.primaryGold),
              child: const Text('تأكيد الشراء',
                  style: TextStyle(color: Colors.black))),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _functions.httpsCallable('purchaseRoomPin').call({
          'roomId': roomId,
          'packageId': pkg['id'],
        });


        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('مبروك! تم تثبيت غرفتك بنجاح 👑'),
              backgroundColor: Colors.green));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(e.toString()), backgroundColor: Colors.red));
        }
      }
    }
  }

  void _showPinRoomSelection(Map<String, dynamic> pkg,
      List<QueryDocumentSnapshot> rooms, UserModel userData) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F1B25),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('اختر الغرفة للتثبيت (${pkg['title']})',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: rooms.length,
                  itemBuilder: (context, index) {
                    final room = rooms[index].data() as Map<String, dynamic>;
                    final roomId = rooms[index].id;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage: NetworkImage(
                            room['roomImage'] ?? room['image'] ?? ''),
                      ),
                      title: Text(room['name'] ?? 'غرفة ملكية',
                          style: const TextStyle(color: Colors.white)),
                      subtitle: const Text('سيتم التثبيت فور التأكيد',
                          style:
                              TextStyle(color: Colors.white38, fontSize: 11)),
                      trailing: const Icon(Icons.chevron_left,
                          color: DesignTokens.primaryGold),
                      onTap: () {
                        Navigator.pop(context);
                        _confirmPinPurchase(
                            pkg, roomId, room['name'], userData);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmPinPurchase(Map<String, dynamic> pkg, String roomId,
      String roomName, UserModel userData) async {
    final int cost = pkg['price'];
    if (userData.points < cost) {
      showInsufficientFundsSheet(context);
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        title: const Text('تأكيد عملية التثبيت',
            style: TextStyle(color: Colors.white)),
        content: Text(
            'هل أنت متأكد من تثبيت غرفة "$roomName" لمدة ${pkg['duration']} يوم مقابل ${_formatNumber(cost)} جوهرة؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: DesignTokens.primaryGold),
            child: const Text('تأكيد الشراء',
                style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _functions.httpsCallable('purchaseRoomPin').call({
          'roomId': roomId,
          'packageId': pkg['id'],
        });


        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('مبروك! تم تثبيت غرفتك بنجاح 👑'),
              backgroundColor: Colors.green));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(e.toString()), backgroundColor: Colors.red));
        }
      }
    }
  }
}

class _StoreTitle {
  const _StoreTitle({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.price,
  });

  final String id;
  final String name;
  final String imageUrl;
  final int price;

  factory _StoreTitle.fromMap(String id, Map<String, dynamic> data) {
    return _StoreTitle(
      id: id,
      name: data['name']?.toString() ?? 'لقب ملكي',
      imageUrl: data['imageUrl']?.toString() ?? '',
      price: (data['price'] as num?)?.toInt() ?? 0,
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(this._tabBar);
  final TabBar _tabBar;
  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;
  @override
  Widget build(context, shrink, overlaps) =>
      Container(color: DesignTokens.backgroundDarkDeep, child: _tabBar);
  @override
  bool shouldRebuild(_SliverAppBarDelegate old) => false;
}

class CardPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.2)
      ..strokeWidth = 1.0;

    final center = Offset(size.width / 2, size.height / 2);
    for (int i = 0; i < 360; i += 15) {
      double radians = i * 3.14159 / 180;
      canvas.drawLine(
          center,
          Offset(center.dx + size.width * 2 * math.cos(radians),
              center.dy + size.height * 2 * math.sin(radians)),
          paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ShelvesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final shelfPaint = Paint()
      ..color = const Color(0xFF2DB38E)
      ..style = PaintingStyle.fill;

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    double padding = 16.0;
    double spacing = 16.0;
    double itemWidth = (size.width - (padding * 2) - spacing) / 2;
    double itemHeight = itemWidth / 1.6;
    double mainSpacing = 35.0;
    double rowFullHeight = itemHeight + mainSpacing;
    double startY = 320;

    for (double y = startY + itemHeight; y < size.height; y += rowFullHeight) {
      canvas.drawRect(Rect.fromLTWH(0, y + 2, size.width, 6), shadowPaint);
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 6), shelfPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class RadialBurstPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..style = PaintingStyle.fill;

    final center = Offset(size.width / 2, size.height / 2);
    const double rayCount = 12;
    const double sweepAngle = 3.14159 * 2 / (rayCount * 2);

    for (int i = 0; i < rayCount; i++) {
      final double startAngle = i * sweepAngle * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: size.width),
        startAngle,
        sweepAngle,
        true,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
