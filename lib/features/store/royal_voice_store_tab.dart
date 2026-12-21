import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../data/royal_voice_catalog.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/royal_privilege_service.dart';
import '../../theme/design_tokens.dart';
import '../../theme/reusable_widgets.dart';
import '../../widgets/mic_frame_widget.dart';
import '../../widgets/purchase_feedback.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

/// عنصر متجر صوتي موحّد (إطار مايك / فقاعة / مقعد)
class _VoiceItem {
  final String key; // style:id | custom:... | url
  final String name;
  final int price;
  final String type; // mic_frame | chat_bubble | royal_seat
  final String currency; // 'points' | 'stars'
  final String? imageUrl;
  final String? docId; // معرف وثيقة Firestore (null للعناصر المدمجة)
  final MicFrameStyle? style;

  const _VoiceItem({
    required this.key,
    required this.name,
    required this.price,
    required this.type,
    this.currency = 'points',
    this.imageUrl,
    this.docId,
    this.style,
  });
}

/// التبويب الجديد في المتجر الملكي: إطارات المايك + الفقاعات + مقاعد رويال
class RoyalVoiceStoreTab extends StatefulWidget {
  final UserModel? userData;

  const RoyalVoiceStoreTab({super.key, required this.userData});

  @override
  State<RoyalVoiceStoreTab> createState() => _RoyalVoiceStoreTabState();
}

class _RoyalVoiceStoreTabState extends State<RoyalVoiceStoreTab>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  Stream<QuerySnapshot>? _inventoryStream;
  String? _inventoryStreamUid;
  final FirestoreService _firestoreService = FirestoreService();
  int _refreshTick = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  void _refresh() => setState(() => _refreshTick++);

  // ---------- بناء عناصر كل قسم ----------

  List<_VoiceItem> _builtinMicFrames() => RoyalVoiceCatalog.micFrames
      .map((f) => _VoiceItem(
          key: VoiceItemKey.style(f.id),
          name: f.name,
          price: f.price,
          type: 'mic_frame',
          style: f))
      .toList();

  List<_VoiceItem> _builtinSeats() => RoyalVoiceCatalog.royalSeats
      .map((s) => _VoiceItem(
          key: VoiceItemKey.style(s.id),
          name: s.name,
          price: s.price,
          type: 'royal_seat',
          style: MicFrameStyle(
              id: s.id,
              name: s.name,
              price: s.price,
              colorA: s.colorA,
              colorB: s.colorB,
              icon: s.icon)))
      .toList();

  _VoiceItem? _voiceItemFromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc, String type) {
    final d = doc.data() ?? {};
    if (d['isActive'] == false) return null;
    final name = (d['name'] ?? '').toString();
    if (name.isEmpty) return null;
    var price = (d['price'] ?? d['coinsPrice'] ?? 0).toInt();
    if (price <= 0) {
      // الأسعار الموحدة للكتالوج الملكي
      price = type == 'mic_frame'
          ? RoyalVoiceCatalog.micFramePrice
          : type == 'chat_bubble'
              ? RoyalVoiceCatalog.bubblePrice
              : RoyalVoiceCatalog.royalSeatPrice;
    }
    final imageUrl =
        (d['imageUrl'] ?? d['url'] ?? '').toString();
    final preset = (d['preset'] ?? d['styleId'] ?? '').toString();
    String key;
    MicFrameStyle? style;
    if (imageUrl.isNotEmpty) {
      key = imageUrl;
    } else if (preset.isNotEmpty &&
        RoyalVoiceCatalog.micFrameById(preset) != null) {
      key = VoiceItemKey.style(preset);
      style = RoyalVoiceCatalog.micFrameById(preset);
    } else if (preset.isNotEmpty &&
        RoyalVoiceCatalog.royalSeatById(preset) != null) {
      final s = RoyalVoiceCatalog.royalSeatById(preset)!;
      key = VoiceItemKey.style(preset);
      style = MicFrameStyle(
          id: s.id,
          name: s.name,
          price: s.price,
          colorA: s.colorA,
          colorB: s.colorB,
          icon: s.icon);
    } else {
      final a = colorFromHex((d['colorA'] ?? '').toString());
      final b = colorFromHex((d['colorB'] ?? '').toString());
      if (a == null || b == null) return null;
      final iconName = (d['icon'] ?? 'workspace_premium').toString();
      key = VoiceItemKey.custom(a, b, iconName);
      style = VoiceItemKey.customStyle(key);
    }
    final currency =
        (d['currencyType'] ?? 'points').toString() == 'stars'
            ? 'stars'
            : 'points';
    return _VoiceItem(
        key: key,
        name: name,
        price: price,
        type: type,
        currency: currency,
        imageUrl: imageUrl.isNotEmpty ? imageUrl : null,
        docId: doc.id,
        style: style);
  }

  // ---------- واجهة ----------

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
          ),
          child: TabBar(
            controller: _tabController,
            labelColor: DesignTokens.primaryGold,
            unselectedLabelColor: DesignTokens.neutralGray500,
            indicatorColor: DesignTokens.primaryGold,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            tabs: const [
              Tab(text: '🎙️ إطارات المايك'),
              Tab(text: '💬 الفقاعات'),
              Tab(text: '🪑 مقاعد رويال'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildSectionGrid(
                  collection: 'mic_styles',
                  type: 'mic_frame',
                  builtins: _builtinMicFrames()),
              _buildSectionGrid(
                  collection: 'bubbles',
                  type: 'chat_bubble',
                  builtins: const []),
              _buildSectionGrid(
                  collection: 'royal_seats',
                  type: 'royal_seat',
                  builtins: _builtinSeats()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionGrid({
    required String collection,
    required String type,
    required List<_VoiceItem> builtins,
  }) {
    final uid = _uid;
    if (uid == null) {
      return _emptyState('سجّل الدخول للمتابعة');
    }
    return FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
      key: ValueKey('$collection-$_refreshTick'),
      future: _db.collection(collection).get(),
      builder: (context, docSnap) {
        final remote = <_VoiceItem>[];
        for (final doc in docSnap.data?.docs ?? <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
          final item = _voiceItemFromDoc(doc, type);
          if (item != null) remote.add(item);
        }
        final items = [...builtins, ...remote];
        if (items.isEmpty) return _emptyState('لا توجد عناصر متاحة حالياً');
        if (_inventoryStreamUid != uid) {
          _inventoryStreamUid = uid;
          _inventoryStream = _db
              .collection('users')
              .doc(uid)
              .collection('inventory')
              .snapshots();
        }
        return StableStreamBuilder<QuerySnapshot>(
          stream: _inventoryStream,
          builder: (context, invSnap) {
            final owned = <String>{};
            for (final d in invSnap.data?.docs ?? []) {
              final data = d.data() as Map<String, dynamic>;
              final k = (data['itemKey'] ?? data['imageUrl'] ?? '').toString();
              if (k.isNotEmpty) owned.add(k);
            }
            final equipped = _equippedKeyFor(type);
            return GridView.builder(
              padding: const EdgeInsets.all(10),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.72,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10),
              itemCount: items.length,
              itemBuilder: (context, i) =>
                  _buildItemCard(items[i], owned, equipped),
            );
          },
        );
      },
    );
  }

  String? _equippedKeyFor(String type) {
    final u = widget.userData;
    if (u == null) return null;
    switch (type) {
      case 'mic_frame':
        return u.currentMicFrame;
      case 'chat_bubble':
        return u.chatBubble;
      case 'royal_seat':
        return u.currentRoyalSeat;
    }
    return null;
  }

  String _equipFieldFor(String type) {
    switch (type) {
      case 'mic_frame': return 'currentMicFrame';
      case 'chat_bubble': return 'chatBubble';
      case 'royal_seat': return 'currentRoyalSeat';
    }
    return '';
  }

  Widget _emptyState(String msg) => Center(
        child: Text(msg,
            style: const TextStyle(color: Colors.white38, fontSize: 14)),
      );

  Widget _buildItemCard(_VoiceItem item, Set<String> owned, String? equipped) {
    final isOwned = owned.contains(item.key) || equipped == item.key;
    final isEquipped = equipped == item.key;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _showItemPreview(item, isOwned, isEquipped),
      child: Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isEquipped
                ? DesignTokens.primaryGold.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildPreview(item),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 2),
          Text('${item.price} ${item.currency == 'stars' ? '⭐ نجمة' : 'نقطة'}',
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
                onPressed: isEquipped
                    ? null
                    : () => _onItemAction(item, isOwned),
                label: isEquipped
                    ? 'مجهّز ✅'
                    : (isOwned ? 'تجهيز' : 'شراء'),
                gradient: isEquipped
                    ? [
                        DesignTokens.semanticDisabled,
                        DesignTokens.semanticDisabled.withValues(alpha: 0.6)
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

  /// نافذة معاينة قبل الشراء — تعرض الفقاعة بحجمها الحقيقي
  /// مع نص تجريبي داخلها كما ستظهر في المحادثة
  void _showItemPreview(_VoiceItem item, bool isOwned, bool isEquipped) {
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
              Text(item.name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${item.price} ${item.currency == 'stars' ? '⭐ نجمة' : 'نقطة'}',
                  style: const TextStyle(
                      color: DesignTokens.primaryGold,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              // معاينة حسب نوع العنصر
              Center(child: _largeItemPreview(item)),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.center,
                child: Text(_previewHint(item),
                    style:
                        const TextStyle(color: Colors.white38, fontSize: 11)),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: RoyalButton(
                  height: 46,
                  fontSize: 14,
                  onPressed: isEquipped
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _onItemAction(item, isOwned);
                        },
                  label: isEquipped
                      ? 'مجهّز ✅'
                      : (isOwned
                          ? _equipLabel(item)
                          : _buyLabel(item)),
                  gradient: isEquipped
                      ? [
                          DesignTokens.semanticDisabled,
                          DesignTokens.semanticDisabled
                              .withValues(alpha: 0.6)
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _previewHint(_VoiceItem item) {
    switch (item.type) {
      case 'mic_frame':
        return 'هكذا سيظهر إطار المايك حول صورتك 🎙️';
      case 'royal_seat':
        return 'هكذا سيظهر مقعدك في الغرف الصوتية 🪑';
      default:
        return 'هكذا ستظهر رسائلك في المحادثات 💬';
    }
  }

  String _buyLabel(_VoiceItem item) {
    switch (item.type) {
      case 'mic_frame':
        return 'شراء الإطار';
      case 'royal_seat':
        return 'شراء المقعد';
      default:
        return 'شراء الفقاعة';
    }
  }

  String _equipLabel(_VoiceItem item) {
    switch (item.type) {
      case 'mic_frame':
        return 'تجهيز الإطار';
      case 'royal_seat':
        return 'تجهيز المقعد';
      default:
        return 'تجهيز الفقاعة';
    }
  }

  /// معاينة كبيرة حسب نوع العنصر: فقاعة دردشة / إطار مايك / مقعد
  Widget _largeItemPreview(_VoiceItem item) {
    if (item.type == 'chat_bubble') {
      return Align(
        alignment: Alignment.centerRight,
        child: _largeBubblePreview(item),
      );
    }
    final avatarChild = Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: DesignTokens.neutralWhite.withValues(alpha: 0.06),
      ),
      child: const Icon(Icons.person,
          color: DesignTokens.neutralGray700, size: 44),
    );
    if (item.type == 'royal_seat') {
      final style = item.style;
      return Container(
        width: 110,
        height: 110,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: style != null
              ? SweepGradient(
                  colors: [style.colorA, style.colorB, style.colorA])
              : null,
          color: style == null ? Colors.white10 : null,
        ),
        padding: const EdgeInsets.all(7),
        child: Container(
          decoration: const BoxDecoration(
              shape: BoxShape.circle, color: Color(0xFF0B0B12)),
          child: Icon(Icons.chair,
              color: style?.colorA ?? Colors.white38, size: 48),
        ),
      );
    }
    // mic_frame
    return MicFrameWidget(
        frameKey: item.key, size: 120, child: avatarChild);
  }

  /// فقاعة بحجم محادثة حقيقي مع نص تجريبي — نفس منطق العرض في الشات
  Widget _largeBubblePreview(_VoiceItem item) {
    final style = item.style;
    final hasImage =
        item.imageUrl != null && item.imageUrl!.isNotEmpty;

    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(
          horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: hasImage || style != null
            ? Colors.transparent
            : DesignTokens.primaryGold,
        gradient: style != null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  style.colorA.withValues(alpha: 0.95),
                  style.colorB.withValues(alpha: 0.95),
                ],
              )
            : null,
        border: style != null
            ? Border.all(
                color: style.colorA.withValues(alpha: 0.7), width: 1.5)
            : null,
        borderRadius: BorderRadius.circular(
            DesignTokens.borderRadiusXl2),
        image: hasImage
            ? DecorationImage(
                image: CachedNetworkImageProvider(item.imageUrl!),
                fit: BoxFit.fill,
              )
            : null,
        boxShadow: style != null
            ? [
                BoxShadow(
                    color: style.colorA.withValues(alpha: 0.45),
                    blurRadius: 12,
                    spreadRadius: 1)
              ]
            : null,
      ),
      foregroundDecoration: style != null
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(
                  DesignTokens.borderRadiusXl2),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.22),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.5],
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('رسالة تجريبية 🌟',
              style: TextStyle(
                  color: style != null &&
                          style.colorB.computeLuminance() > 0.55
                      ? Colors.black87
                      : Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text('هكذا ستظهر فقاعة "$item.name" في محادثاتك',
              style: TextStyle(
                  color: style != null &&
                          style.colorB.computeLuminance() > 0.55
                      ? Colors.black54
                      : Colors.white70,
                  fontSize: 11)),
          const SizedBox(height: 4),
          Text('10:30 م ✓✓',
              style: TextStyle(
                  color: style != null &&
                          style.colorB.computeLuminance() > 0.55
                      ? Colors.black38
                      : Colors.white54,
                  fontSize: 9)),
        ],
      ),
    );
    return bubble;
  }

  Widget _buildPreview(_VoiceItem item) {
    final avatarChild = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: DesignTokens.neutralWhite.withValues(alpha: 0.06),
      ),
      child: const Icon(Icons.person,
          color: DesignTokens.neutralGray700, size: 26),
    );
    if (item.type == 'royal_seat') {
      // معاينة المقعد: أيقونة كرسي بإطار لوني
      final style = item.style;
      return Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: style != null
              ? SweepGradient(colors: [style.colorA, style.colorB, style.colorA])
              : null,
          color: style == null ? Colors.white10 : null,
        ),
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: const BoxDecoration(
              shape: BoxShape.circle, color: Color(0xFF0B0B12)),
          child: Icon(Icons.chair,
              color: style?.colorA ?? Colors.white38, size: 24),
        ),
      );
    }
    if (item.type == 'chat_bubble') {
      if (item.imageUrl != null && item.imageUrl!.isNotEmpty) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SmartCachedImage(
            imageUrl: item.imageUrl!,
            width: 56,
            height: 40,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => _bubblePlaceholder(),
          ),
        );
      }
      // فقاعة إجرائية: تدرّج لوني + أيقونة + لمعان علوي (شكل ثلاثي الأبعاد)
      final style = item.style;
      if (style != null) {
        return Container(
          width: 64,
          height: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                style.colorA.withValues(alpha: 0.95),
                style.colorB.withValues(alpha: 0.95),
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: style.colorA.withValues(alpha: 0.8), width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: style.colorA.withValues(alpha: 0.5),
                  blurRadius: 10,
                  spreadRadius: 1)
            ],
          ),
          child: Stack(
            children: [
              // لمعان علوي
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.55],
                    ),
                  ),
                ),
              ),
              Center(
                child: Icon(style.icon,
                    color: Colors.white.withValues(alpha: 0.9),
                    size: 18),
              ),
            ],
          ),
        );
      }
      return _bubblePlaceholder();
    }
    // mic_frame
    return MicFrameWidget(
        frameKey: item.key, size: 56, child: avatarChild);
  }

  Widget _bubblePlaceholder() {
    return Container(
      width: 56,
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A38),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DesignTokens.primaryGold.withValues(alpha: 0.4)),
      ),
      child: const Icon(Icons.chat_bubble_outline,
          color: DesignTokens.primaryGold, size: 20),
    );
  }

  // ---------- الشراء والتجهيز ----------

  Future<void> _onItemAction(_VoiceItem item, bool isOwned) async {
    final uid = _uid;
    if (uid == null) return;
    if (!isOwned) {
      await _purchaseItem(item, uid);
    } else {
      await _equipItem(item, uid);
    }
  }

  /// السعر الفعلي: خصم 20% لمالكي امتياز store_coupons (باقات VIP)
  int _effectivePrice(_VoiceItem item) {
    final u = widget.userData;
    if (u == null) return item.price;
    final hasDiscount = RoyalPrivilegeService.hasPrivilege(
      userLevel: u.userLevel,
      privilegeSettings: Map<String, dynamic>.from(u.privilegeSettings),
      privileges: const [],
      id: 'store_coupons',
    );
    return hasDiscount ? (item.price * 0.8).round() : item.price;
  }

  Future<void> _purchaseItem(_VoiceItem item, String uid) async {
    final price = _effectivePrice(item);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('اقتناء عنصر ملكي',
            style: TextStyle(color: Colors.white)),
        content: Text(
            'شراء "${item.name}" مقابل $price ${item.currency == 'stars' ? 'نجمة ⭐' : 'نقطة'}؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء',
                  style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: DesignTokens.primaryGold),
            child: const Text('شراء',
                style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      // الشراء يتم عبر Cloud Function — السعر والرصيد يُتحققان في السيرفر
      final result = await FirebaseFunctions.instance
          .httpsCallable('purchaseVoiceItem')
          .call<Map<String, dynamic>>({
        'type': item.type,
        if (item.docId != null) 'docId': item.docId,
        'itemKey': item.key,
        'name': item.name,
      });
      final charged = (result.data['price'] as num?)?.toInt() ?? price;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(charged < item.price
                ? 'تم الشراء بنجاح بخصم 20% ✨'
                : 'تم الشراء بنجاح ✨'),
            backgroundColor: Colors.green));
      }
      _refresh();
      // عند شراء إطار مايك: نحفظ لونه الأساسي كلون هالة للغرفة
      if (item.type == 'mic_frame') {
        final accent = micFrameAccentFor(item.key);
        if (accent != null) {
          await _firestoreService.updateSingleField(
              uid, 'micAccentColor', accent.toARGB32().toRadixString(16));
        }
      }
    } catch (e) {
      if (mounted) {
        showPurchaseError(context, e, fallback: 'خطأ في الشراء');
      }
    }
  }

  Future<void> _equipItem(_VoiceItem item, String uid) async {
    final field = _equipFieldFor(item.type);
    if (field.isEmpty) return;
    try {
      await _firestoreService.updateSingleField(uid, field, item.key);
      if (item.type == 'mic_frame') {
        final accent = micFrameAccentFor(item.key);
        if (accent != null) {
          await _firestoreService.updateSingleField(
              uid, 'micAccentColor', accent.toARGB32().toRadixString(16));
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تم تجهيز "${item.name}" ✅'),
            backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر التجهيز: $e'), backgroundColor: Colors.redAccent));
      }
    }
  }
}
