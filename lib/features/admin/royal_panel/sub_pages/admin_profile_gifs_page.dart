import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../services/storage_service.dart';
import '../../../../services/notifications_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

/// إدارة زخارف البروفايل المتحركة (GIF):
/// elite_frame | military_frame | animated_profile | profile_deco
///_collection: profile_gifs — كل عنصر يخزن kind + imageUrl (رابط GIF)
class AdminProfileGifsPage extends StatefulWidget {
  const AdminProfileGifsPage({super.key});

  @override
  State<AdminProfileGifsPage> createState() => _AdminProfileGifsPageState();
}

class _AdminProfileGifsPageState extends State<AdminProfileGifsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color gold = const Color(0xFFC5A059);

  static const _sections = [
    ('elite_frame', 'إطار النخبة', 'eliteFrameGif'),
    ('military_frame', 'الإطار العسكري', 'militaryFrameGif'),
    ('animated_profile', 'البروفايل المتحرك', 'animatedProfileGif'),
    ('profile_deco', 'زخارف البروفايل', 'profileDecoGif'),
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

  String _equipFieldFor(String kind) {
    for (final s in _sections) {
      if (s.$1 == kind) return s.$3;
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
          title: const Text('زخارف البروفايل المتحركة (GIF)',
              style: TextStyle(color: Colors.white)),
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelColor: gold,
            unselectedLabelColor: Colors.white38,
            indicatorColor: gold,
            tabs: const [
              Tab(text: 'إطار النخبة'),
              Tab(text: 'الإطار العسكري'),
              Tab(text: 'بروفايل متحرك'),
              Tab(text: 'زخارف'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            for (final s in _sections) _buildKindTab(s.$1, s.$2),
          ],
        ),
      ),
    );
  }

  Widget _buildKindTab(String kind, String title) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _showItemDialog(kind, null),
              icon: const Icon(Icons.add, color: Colors.black),
              label: Text('إضافة $title جديد (GIF)',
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
            stream: _db
                .collection('profile_gifs')
                .where('kind', isEqualTo: kind)
                .snapshots(),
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
                  final url = (d['imageUrl'] ?? d['url'] ?? '').toString();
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
                            child: Center(
                              child: url.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: SmartCachedImage(
                                        imageUrl: url,
                                        width: 52,
                                        height: 52,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) =>
                                            _iconThumb(),
                                      ),
                                    )
                                  : _iconThumb(),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(d['name'] ?? 'بدون اسم',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                          Text(
                              '${d['price'] ?? 0} نقطة'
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
                                  onPressed: () => _showGrantDialog(doc, kind),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.edit,
                                      color: Colors.blueAccent, size: 16),
                                  onPressed: () => _showItemDialog(kind, doc),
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

  Widget _iconThumb() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
          color: gold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10)),
      child: const Icon(Icons.gif, color: Colors.pinkAccent, size: 22),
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
      DocumentSnapshot<Map<String, dynamic>> doc, String kind) async {
    final royalIdCtrl = TextEditingController();
    var busy = false;
    final d = doc.data() ?? <String, dynamic>{};
    final gifUrl = (d['imageUrl'] ?? d['url'] ?? '').toString();
    if (gifUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذا العنصر بدون رابط GIF')));
      return;
    }
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          title: Text('منح "${(d['name'] ?? '').toString()}" لعضو',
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
                        final itemName = (d['name'] ?? '').toString();
                        final kindLabel = _sections
                            .firstWhere((s) => s.$1 == kind,
                                orElse: () => ('', 'زخرفة', ''))
                            .$2;
                        final field = _equipFieldFor(kind);
                        await _db.runTransaction((tx) async {
                          tx.set(uref.collection('inventory').doc(), {
                            'type': kind,
                            'itemKey': gifUrl,
                            'name': itemName,
                            'price': 0,
                            'grantedByAdmin': true,
                            'boughtAt': FieldValue.serverTimestamp(),
                          });
                          if (field.isNotEmpty) {
                            tx.update(uref, {field: gifUrl});
                          }
                        });
                        await NotificationsService.notifyRoyalGrant(
                          userId: memberUid,
                          title: 'منح ملكي جديد ✨',
                          body:
                              'قام الديوان الملكي بمنحك $kindLabel "${itemName.isEmpty ? 'زخرفة' : itemName}" وتم تجهيزه في حسابك.',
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

  /// حوار إضافة/تعديل — رفع ملف GIF أو لصق رابط
  void _showItemDialog(
      String kind, DocumentSnapshot<Map<String, dynamic>>? doc) {
    final d = doc?.data() ?? <String, dynamic>{};
    final nameCtrl = TextEditingController(text: d['name'] ?? '');
    final priceCtrl = TextEditingController(text: '${d['price'] ?? 0}');
    final urlCtrl = TextEditingController(
        text: (d['imageUrl'] ?? d['url'] ?? '').toString());
    bool isActive = d['isActive'] != false;
    var busy = false;
    String? localPreview;

    Future<void> pickAndUpload(StateSetter setD) async {
      try {
        final picker = ImagePicker();
        final XFile? file = await picker.pickImage(
            source: ImageSource.gallery, imageQuality: 100);
        if (file == null) return;
        setD(() => busy = true);
        final url = await StorageService.uploadAvatarFrame(
            'profile_gif_${DateTime.now().millisecondsSinceEpoch}',
            kIsWeb ? file : File(file.path));
        urlCtrl.text = url;
        setD(() {
          localPreview = url;
          busy = false;
        });
      } catch (e) {
        setD(() => busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ رفع: $e')));
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          title: Text(doc == null ? 'إضافة عنصر GIF جديد' : 'تعديل العنصر',
              style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(nameCtrl, 'اسم العنصر', Icons.label),
                _field(priceCtrl, 'السعر بالنقاط', Icons.stars, number: true),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => pickAndUpload(setD),
                  icon: const Icon(Icons.upload_file,
                      color: Colors.pinkAccent, size: 18),
                  label: const Text('رفع ملف GIF من الجهاز',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.pinkAccent)),
                ),
                const SizedBox(height: 8),
                _field(urlCtrl, 'أو رابط GIF مباشر (.gif)', Icons.link),
                if ((localPreview ?? urlCtrl.text).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SmartNetworkImage(
                        localPreview ?? urlCtrl.text,
                        height: 90,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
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
                        final url = urlCtrl.text.trim();
                        if (url.isEmpty) {
                          throw Exception('رابط الـGIF مطلوب');
                        }
                        final data = <String, dynamic>{
                          'kind': kind,
                          'name': nameCtrl.text.trim(),
                          'price': int.tryParse(priceCtrl.text) ?? 0,
                          'imageUrl': url,
                          'url': url,
                          'isActive': isActive,
                        };
                        if (doc == null) {
                          await _db.collection('profile_gifs').add(data);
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
      style: const TextStyle(color: Colors.white),
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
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
