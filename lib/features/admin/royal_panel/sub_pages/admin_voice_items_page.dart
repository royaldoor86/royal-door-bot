import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../data/royal_voice_catalog.dart';
import '../../../../services/notifications_service.dart';
import '../../../../widgets/mic_frame_widget.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

/// إدارة عناصر الصوت الملكية: إطارات المايك + الفقاعات + مقاعد رويال
/// المجموعات: mic_styles | bubbles | royal_seats
class AdminVoiceItemsPage extends StatefulWidget {
  const AdminVoiceItemsPage({super.key});

  @override
  State<AdminVoiceItemsPage> createState() => _AdminVoiceItemsPageState();
}

class _AdminVoiceItemsPageState extends State<AdminVoiceItemsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color gold = const Color(0xFFC5A059);

  static const _sections = [
    ('mic_styles', 'إطارات المايك', 'mic_frame'),
    ('bubbles', 'الفقاعات', 'chat_bubble'),
    ('royal_seats', 'مقاعد رويال', 'royal_seat'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _sections.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// نفس منطق المتجر: يحسب مفتاح العنصر من بيانات الوثيقة
  String _itemKeyFor(Map<String, dynamic>? dRaw) {
    final d = dRaw ?? <String, dynamic>{};
    final imageUrl = (d['imageUrl'] ?? d['url'] ?? '').toString();
    if (imageUrl.isNotEmpty) return imageUrl;
    final preset = (d['preset'] ?? d['styleId'] ?? '').toString();
    if (preset.isNotEmpty) return 'style:$preset';
    final a = colorFromHex((d['colorA'] ?? '').toString());
    final b = colorFromHex((d['colorB'] ?? '').toString());
    if (a != null && b != null) {
      return VoiceItemKey.custom(
          a, b, (d['icon'] ?? 'workspace_premium').toString());
    }
    return '';
  }

  String _equipFieldFor(String type) {
    switch (type) {
      case 'mic_frame':
        return 'currentMicFrame';
      case 'chat_bubble':
        return 'chatBubble';
      case 'royal_seat':
        return 'currentRoyalSeat';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF021412),
        appBar: AppBar(
          backgroundColor: const Color(0xFF042F2C),
          title: const Text('عناصر المايك والفقاعات والمقاعد',
              style: TextStyle(color: Colors.white)),
          bottom: TabBar(
            controller: _tabController,
            labelColor: gold,
            unselectedLabelColor: Colors.white38,
            indicatorColor: gold,
            tabs: const [
              Tab(text: 'إطارات المايك'),
              Tab(text: 'الفقاعات'),
              Tab(text: 'مقاعد رويال'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            for (final s in _sections) _buildCollectionTab(s.$1, s.$2, s.$3),
          ],
        ),
      ),
    );
  }

  Widget _buildCollectionTab(String collection, String title, String type) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _showItemDialog(collection, type, null),
              icon: const Icon(Icons.add, color: Colors.black),
              label: Text('إضافة $title جديد',
                  style: const TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: gold,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ),
        Expanded(
          child: StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _db.collection(collection).snapshots(),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(
                    child: CircularProgressIndicator(color: Color(0xFFC5A059)));
              }
              final docs = snap.data!.docs;
              if (docs.isEmpty) {
                return Center(
                  child: Text('لا توجد عناصر في $title',
                      style: const TextStyle(color: Colors.white38)),
                );
              }
              return GridView.builder(
                gridDelegate: adminGridDelegate(context,
                    childAspectRatio: 0.85, spacing: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: docs.length,
                itemBuilder: (context, i) {
                  final doc = docs[i];
                  final d = doc.data();
                  final active = d['isActive'] != false;
                  return Card(
                    margin: EdgeInsets.zero,
                    color: Colors.white.withValues(alpha: 0.04),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                            color: active
                                ? gold.withValues(alpha: 0.3)
                                : Colors.white10)),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        children: [
                          SizedBox(
                              height: 56,
                              child: Center(child: _buildThumb(d, type))),
                          const SizedBox(height: 4),
                          Text(d['name'] ?? 'بدون اسم',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                          Text(
                              '${d['price'] ?? d['coinsPrice'] ?? 0} نقطة'
                              '${active ? '' : ' • غير مفعّل'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: active ? gold : Colors.white38,
                                  fontSize: 10)),
                          const Spacer(),
                          Theme(
                            data: Theme.of(context).copyWith(
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  icon: Icon(
                                      active
                                          ? Icons.toggle_on
                                          : Icons.toggle_off,
                                      color: active
                                          ? Colors.green
                                          : Colors.white38,
                                      size: 18),
                                  onPressed: () => doc.reference
                                      .update({'isActive': !active}),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.card_giftcard,
                                      color: Colors.amber, size: 16),
                                  tooltip: 'منح لعضو',
                                  onPressed: () => _showGrantDialog(doc, type),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.edit,
                                      color: Colors.blueAccent, size: 16),
                                  onPressed: () =>
                                      _showItemDialog(collection, type, doc),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.delete,
                                      color: Colors.redAccent, size: 16),
                                  onPressed: () => _confirmDelete(doc),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildThumb(Map<String, dynamic> d, String type) {
    final url = (d['imageUrl'] ?? d['url'] ?? '').toString();
    if (url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SmartCachedImage(
          imageUrl: url,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorWidget: (_, __, ___) => _iconThumb(type),
        ),
      );
    }
    return _iconThumb(type);
  }

  Widget _iconThumb(String type) {
    final icon = type == 'chat_bubble'
        ? Icons.chat_bubble
        : type == 'royal_seat'
            ? Icons.chair
            : Icons.mic;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
          color: gold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: gold, size: 22),
    );
  }

  Future<void> _confirmDelete(
      DocumentSnapshot<Map<String, dynamic>> doc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('حذف العنصر', style: TextStyle(color: Colors.white)),
        content: const Text('هل أنت متأكد من حذف هذا العنصر؟',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) await doc.reference.delete();
  }

  /// منح العنصر لعضو عبر Royal ID — يضيفه للمخزون ويجهّزه مباشرة
  Future<void> _showGrantDialog(
      DocumentSnapshot<Map<String, dynamic>> doc, String type) async {
    final royalIdCtrl = TextEditingController();
    var busy = false;
    final itemKey = _itemKeyFor(doc.data() ?? <String, dynamic>{});
    if (itemKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذا العنصر غير مكتمل (لا صورة/لون)')));
      return;
    }
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          title: Text('منح "${(doc.data()?['name'] ?? '').toString()}" لعضو',
              style: const TextStyle(color: Colors.white, fontSize: 16)),
          content: TextField(
            controller: royalIdCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'Royal ID للعضو',
              labelStyle: TextStyle(color: Colors.white54),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      setD(() => busy = true);
                      try {
                        final q = await _db
                            .collection('users')
                            .where('royalId',
                                isEqualTo: royalIdCtrl.text.trim())
                            .limit(1)
                            .get();
                        if (q.docs.isEmpty) {
                          throw Exception('العضو غير موجود');
                        }
                        final uref = q.docs.first.reference;
                        final memberUid = q.docs.first.id;
                        final itemName = (doc.data()?['name'] ?? '').toString();
                        final typeLabel = type == 'chat_bubble'
                            ? 'فقاعة'
                            : type == 'royal_seat'
                                ? 'مقعد رويال'
                                : 'إطار مايك';
                        final field = _equipFieldFor(type);
                        await _db.runTransaction((tx) async {
                          tx.set(uref.collection('inventory').doc(), {
                            'type': type,
                            'itemKey': itemKey,
                            'name': itemName,
                            'price': 0,
                            'grantedByAdmin': true,
                            'boughtAt': FieldValue.serverTimestamp(),
                          });
                          if (field.isNotEmpty) {
                            tx.update(uref, {field: itemKey});
                          }
                        });
                        await NotificationsService.notifyRoyalGrant(
                          userId: memberUid,
                          title: 'منح ملكي جديد 🎁',
                          body:
                              'قام الديوان الملكي بمنحك $typeLabel "${itemName.isEmpty ? 'عنصر صوتي' : itemName}" وتم تجهيزه في حسابك.',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('تم المنح والتجهيز ✅')));
                        }
                      } catch (e) {
                        setD(() => busy = false);
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text('خطأ: $e')));
                      }
                    },
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('منح'),
            ),
          ],
        ),
      ),
    );
  }

  /// حوار إضافة/تعديل عنصر — الحقول تختلف حسب النوع
  void _showItemDialog(String collection, String type,
      DocumentSnapshot<Map<String, dynamic>>? doc) {
    final d = doc?.data() ?? <String, dynamic>{};
    final nameCtrl = TextEditingController(text: d['name'] ?? '');
    final priceCtrl =
        TextEditingController(text: '${d['price'] ?? d['coinsPrice'] ?? 0}');
    final urlCtrl = TextEditingController(
        text: (d['imageUrl'] ?? d['url'] ?? '').toString());
    final colorACtrl =
        TextEditingController(text: (d['colorA'] ?? '').toString());
    final colorBCtrl =
        TextEditingController(text: (d['colorB'] ?? '').toString());
    String preset = (d['preset'] ?? d['styleId'] ?? '').toString();
    String iconName = (d['icon'] ?? 'workspace_premium').toString();
    bool isActive = d['isActive'] != false;
    var busy = false;

    final presets = type == 'royal_seat'
        ? RoyalVoiceCatalog.royalSeats.map((s) => s.id).toList()
        : RoyalVoiceCatalog.micFrames.map((f) => f.id).toList();
    const icons = [
      'workspace_premium',
      'diamond',
      'bolt',
      'favorite',
      'shield',
      'eco',
      'whatshot',
      'ac_unit',
      'star',
      'dark_mode',
      'chair',
      'auto_awesome',
      'military_tech',
      'local_fire_department',
      'mic',
      'nights_stay',
      'waves',
      'flutter_dash',
      'crown'
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          title: Text(doc == null ? 'إضافة عنصر جديد' : 'تعديل العنصر',
              style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(nameCtrl, 'اسم العنصر', Icons.label),
                _field(priceCtrl, 'السعر بالنقاط', Icons.stars, number: true),
                if (type != 'royal_seat' || true)
                  _field(urlCtrl, 'رابط صورة (اختياري — يتجاوز التصميم)',
                      Icons.link),
                if (type != 'chat_bubble') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: presets.contains(preset) && preset.isNotEmpty
                        ? preset
                        : null,
                    dropdownColor: const Color(0xFF1A1A2E),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                        labelText: 'تصميم جاهز (Preset)',
                        labelStyle: TextStyle(color: Colors.white54)),
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('— بدون —')),
                      ...presets.map(
                          (p) => DropdownMenuItem(value: p, child: Text(p))),
                    ],
                    onChanged: (v) => setD(() => preset = v ?? ''),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                          child: _field(
                              colorACtrl, 'لون أساسي #RRGGBB', Icons.palette,
                              number: false)),
                      const SizedBox(width: 8),
                      Expanded(
                          child: _field(
                              colorBCtrl, 'لون ثانوي #RRGGBB', Icons.palette,
                              number: false)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: icons.contains(iconName) ? iconName : null,
                    dropdownColor: const Color(0xFF1A1A2E),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                        labelText: 'الأيقونة',
                        labelStyle: TextStyle(color: Colors.white54)),
                    items: icons
                        .map((i) => DropdownMenuItem(value: i, child: Text(i)))
                        .toList(),
                    onChanged: (v) => setD(() => iconName = v ?? iconName),
                  ),
                ],
                SwitchListTile(
                  value: isActive,
                  onChanged: (v) => setD(() => isActive = v),
                  title: const Text('مفعّل في المتجر',
                      style: TextStyle(color: Colors.white70, fontSize: 14)),
                  activeThumbColor: gold,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      setD(() => busy = true);
                      try {
                        final imageUrl = urlCtrl.text.trim();
                        if (imageUrl.isNotEmpty) {
                          final uri = Uri.tryParse(imageUrl);
                          if (uri == null ||
                              uri.host.isEmpty ||
                              !(uri.isScheme('http') ||
                                  uri.isScheme('https'))) {
                            setD(() => busy = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'رابط الصورة غير صالح — يجب أن يكون رابط http/https صحيحاً')));
                            return;
                          }
                        }
                        final data = <String, dynamic>{
                          'name': nameCtrl.text.trim(),
                          'price': int.tryParse(priceCtrl.text) ?? 0,
                          'coinsPrice': int.tryParse(priceCtrl.text) ?? 0,
                          'isActive': isActive,
                        };
                        if (imageUrl.isNotEmpty) {
                          data['url'] = imageUrl;
                          data['imageUrl'] = imageUrl;
                        }
                        if (type != 'chat_bubble') {
                          if (preset.isNotEmpty) data['preset'] = preset;
                          if (colorACtrl.text.trim().isNotEmpty) {
                            data['colorA'] = colorACtrl.text.trim();
                          }
                          if (colorBCtrl.text.trim().isNotEmpty) {
                            data['colorB'] = colorBCtrl.text.trim();
                          }
                          data['icon'] = iconName;
                        }
                        if (doc == null) {
                          await _db.collection(collection).add(data);
                        } else {
                          await doc.reference.update(data);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        setD(() => busy = false);
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text('خطأ: $e')));
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: gold),
              child: const Text('حفظ', style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon,
      {bool number = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
        prefixIcon: Icon(icon, color: gold, size: 18),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none),
      ),
    );
  }
}
