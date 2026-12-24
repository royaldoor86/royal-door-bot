import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../../../core/royal_id_key.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

/// إدارة "ايديات الغرف" — منفصلة تماماً عن المعرفات الملكية (special_ids).
/// المعرف يُشترى من المتجر ثم يُسند من معلومات الغرفة على أي غرفة يملكها المستخدم.
class AdminRoomIdsPage extends StatefulWidget {
  const AdminRoomIdsPage({super.key});

  @override
  State<AdminRoomIdsPage> createState() => _AdminRoomIdsPageState();
}

class _AdminRoomIdsPageState extends State<AdminRoomIdsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  final Color bgColor = const Color(0xFF0A1F1C);
  final Color goldColor = const Color(0xFFD4AF37);

  static const List<String> _categories = [
    'مقترح',
    'الأفضل',
    'ملحمي',
    'نادر',
    'شائع',
    'ملكي'
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('إدارة ايديات الغرف',
              style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          centerTitle: true,
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: goldColor,
            labelColor: goldColor,
            unselectedLabelColor: Colors.white38,
            tabs: const [
              Tab(text: 'سوق ايديات الغرف'),
              Tab(text: 'المُسندة والمملوكة'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildStoreManagement(),
            _buildAssignedTab(),
          ],
        ),
      ),
    );
  }

  // ---------------- تبويب السوق ----------------

  Widget _buildStoreManagement() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          child: ElevatedButton.icon(
            onPressed: () => _showIdDialog(),
            icon: const Icon(Icons.add_circle, color: Colors.black),
            label: const Text('إضافة معرف غرفة للمتجر',
                style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
            style: ElevatedButton.styleFrom(
              backgroundColor: goldColor,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15)),
            ),
          ),
        ),
        Expanded(
          child: StableStreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('room_ids')
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: Colors.amber));
              }

              final docs = snapshot.data?.docs ?? [];

              if (docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.meeting_room_outlined,
                          size: 100, color: goldColor.withValues(alpha: 0.2)),
                      const SizedBox(height: 20),
                      const Text('لا توجد معرفات غرف في المتجر حالياً',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 18)),
                    ],
                  ),
                );
              }

              return GridView.builder(
                gridDelegate: adminGridDelegate(context,
                    childAspectRatio: 1.0, spacing: 10),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  return _buildIdItem(docs[index].id, data);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildIdItem(String id, Map<String, dynamic> data) {
    final currencyIcon = (data['currencyType'] ?? 'stars') == 'points'
        ? Icons.circle
        : Icons.stars;
    final currencyColor = (data['currencyType'] ?? 'stars') == 'points'
        ? Colors.cyanAccent
        : Colors.amber;
    final value = (data['value'] ?? data['roomId'] ?? '---').toString();
    final isSold = data['isSold'] == true;
    final status = (data['status'] ?? '').toString();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
            color: isSold
                ? Colors.green.withValues(alpha: 0.4)
                : goldColor.withValues(alpha: 0.2)),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Icon(
              isSold
                  ? (status == 'applied'
                      ? Icons.meeting_room
                      : Icons.workspace_premium)
                  : Icons.sell_outlined,
              color: isSold ? Colors.greenAccent : Colors.amber,
              size: 26),
          const SizedBox(height: 6),
          Expanded(
            child: Center(
              child: Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('السعر: ${data['price']}',
                  style: const TextStyle(color: Colors.white54, fontSize: 11)),
              const SizedBox(width: 4),
              Icon(currencyIcon, size: 13, color: currencyColor),
            ],
          ),
          Text('الفئة: ${data['category'] ?? '---'}',
              style: const TextStyle(color: Colors.white54, fontSize: 10)),
          Text(
            isSold
                ? (status == 'applied' ? 'مسند لغرفة' : 'مملوك')
                : 'معروض للبيع',
            style: TextStyle(
                color: isSold ? Colors.greenAccent : Colors.orangeAccent,
                fontSize: 10,
                fontWeight: FontWeight.bold),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.edit,
                    color: Colors.blueAccent, size: 18),
                onPressed: () => _showIdDialog(existingId: id, data: data),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.delete_forever,
                    color: Colors.redAccent, size: 18),
                onPressed: () => _confirmDelete(id, value),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDelete(String id, String value) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: Text('حذف معرف الغرفة',
            style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
        content: Text('هل أنت متأكد من حذف المعرف "$value"؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء',
                  style: TextStyle(color: Colors.white38))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _db.collection('room_ids').doc(id).delete();
            },
            child: const Text('حذف', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  // ---------------- تبويب المسندة والمملوكة ----------------

  Widget _buildAssignedTab() {
    return StableStreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('room_ids')
          .where('isSold', isEqualTo: true)
          .limit(200)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }
        // ترتيب محلي — يتجنب الحاجة لفهرس مركّب (isSold + soldAt)
        final docs = (snapshot.data?.docs ?? [])..sort((a, b) {
            final at = (a.data() as Map<String, dynamic>)['soldAt']
                as Timestamp?;
            final bt = (b.data() as Map<String, dynamic>)['soldAt']
                as Timestamp?;
            return (bt?.millisecondsSinceEpoch ?? 0)
                .compareTo(at?.millisecondsSinceEpoch ?? 0);
          });
        if (docs.isEmpty) {
          return const Center(
            child: Text('لا توجد معرفات مباعة أو مسندة بعد',
                style: TextStyle(color: Colors.white38)),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final value = (data['value'] ?? '---').toString();
            final status = (data['status'] ?? 'owned').toString();
            final appliedRoomId = (data['appliedRoomId'] ?? '').toString();
            final ownerUid =
                (data['ownerUid'] ?? data['purchasedByUid'] ?? '').toString();
            return Card(
              color: const Color(0xFF1A1A2E),
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: Icon(
                    status == 'applied'
                        ? Icons.meeting_room
                        : Icons.workspace_premium,
                    color: status == 'applied'
                        ? Colors.greenAccent
                        : Colors.amber),
                title: Text(value,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        status == 'applied'
                            ? 'مسند للغرفة: $appliedRoomId'
                            : 'مملوك — بانتظار التعيين على غرفة',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                    Text('المالك: $ownerUid',
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 10)),
                  ],
                ),
                trailing: appliedRoomId.isNotEmpty
                    ? FutureBuilder<DocumentSnapshot>(
                        future: _db.collection('rooms').doc(appliedRoomId).get(),
                        builder: (context, roomSnap) {
                          final roomData = roomSnap.data?.data()
                              as Map<String, dynamic>?;
                          final roomName = roomData?['name']?.toString();
                          return Text(roomName ?? appliedRoomId,
                              style: TextStyle(
                                  color: goldColor, fontSize: 12));
                        },
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }

  // ---------------- نافذة الإضافة/التعديل ----------------

  void _showIdDialog({String? existingId, Map<String, dynamic>? data}) {
    final isEdit = existingId != null;
    final valueController =
        TextEditingController(text: isEdit ? (data?['value'] ?? '')?.toString() ?? '' : '');
    final priceController =
        TextEditingController(text: isEdit ? (data?['price'] ?? '')?.toString() ?? '' : '');
    String category = (data?['category'] ?? 'شائع').toString();
    String currencyType = (data?['currencyType'] ?? 'stars').toString();
    String imageUrl = (data?['imageUrl'] ?? '').toString();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          title: Text(isEdit ? 'تعديل معرف الغرفة' : 'إضافة معرف غرفة جديد',
              style:
                  TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLabel('صورة المعرف (اختيارية — GIF/صورة)'),
                Container(
                  width: double.infinity,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: goldColor.withValues(alpha: 0.3)),
                  ),
                  child: imageUrl.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SmartNetworkImage(imageUrl,
                              fit: BoxFit.contain),
                        )
                      : Center(
                          child: Icon(Icons.meeting_room_outlined,
                              size: 50,
                              color: goldColor.withValues(alpha: 0.5)),
                        ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () async {
                    final pickedFile = await _picker
                        .pickImage(source: ImageSource.gallery);
                    if (pickedFile != null) {
                      try {
                        final bytes = await pickedFile.readAsBytes();
                        final ext =
                            _roomIdImageExtension(pickedFile.name, pickedFile.path);
                        final fileName =
                            'room_id_${DateTime.now().millisecondsSinceEpoch}.$ext';
                        final ref = _storage
                            .ref()
                            .child('room_ids')
                            .child(fileName);
                        final uploadTask = await ref.putData(bytes,
                            SettableMetadata(
                                contentType: _roomIdImageContentType(ext)));
                        final uploadedUrl =
                            await uploadTask.ref.getDownloadURL();
                        if (mounted) {
                          setModalState(() => imageUrl = uploadedUrl);
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('خطأ في الرفع: $e'),
                                backgroundColor: Colors.red),
                          );
                        }
                      }
                    }
                  },
                  icon: const Icon(Icons.upload_file, color: Colors.black),
                  label: Text(imageUrl.isEmpty ? 'رفع صورة' : 'تغيير الصورة',
                      style: const TextStyle(color: Colors.black)),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: goldColor,
                      foregroundColor: Colors.black),
                ),
                const SizedBox(height: 15),
                _buildLabel(
                    'قيمة المعرف — أي صيغة تعمل: 8 أرقام/حروف/مختلط، 6، أو حتى رمز واحد'),
                TextField(
                  controller: valueController,
                  enabled: !isEdit || (data?['isSold'] != true),
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDeco('مثال: 12345678, ROYAL88, X, 7-7-7'),
                ),
                const SizedBox(height: 15),
                _buildLabel('نوع العملة للسعر'),
                Row(
                  children: [
                    Expanded(
                        child: _buildChoiceChip(
                            'نجوم', 'stars', currencyType,
                            (val) => setModalState(() => currencyType = val))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _buildChoiceChip('نقاط 🍎', 'points',
                            currencyType,
                            (val) => setModalState(() => currencyType = val))),
                  ],
                ),
                const SizedBox(height: 15),
                _buildLabel('السعر المطلوب'),
                TextField(
                  controller: priceController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDeco('أدخل القيمة الرقمية'),
                ),
                const SizedBox(height: 15),
                _buildLabel('الفئة'),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _categories.contains(category)
                          ? category
                          : 'شائع',
                      dropdownColor: const Color(0xFF1A1A2E),
                      isExpanded: true,
                      items: _categories
                          .map((e) => DropdownMenuItem(
                              value: e,
                              child: Text(e,
                                  style:
                                      const TextStyle(color: Colors.white))))
                          .toList(),
                      onChanged: (v) =>
                          setModalState(() => category = v ?? 'شائع'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء',
                    style: TextStyle(color: Colors.white38))),
            ElevatedButton(
              onPressed: () async {
                await _saveId(
                  ctx,
                  existingId: existingId,
                  value: valueController.text.trim(),
                  price: int.tryParse(priceController.text.trim()) ?? 0,
                  currencyType: currencyType,
                  category: category,
                  imageUrl: imageUrl,
                  setModalState: setModalState,
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: goldColor),
              child: Text(isEdit ? 'حفظ التعديلات' : 'حفظ ونشر الآن',
                  style: const TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveId(
    BuildContext ctx, {
    String? existingId,
    required String value,
    required int price,
    required String currencyType,
    required String category,
    required String imageUrl,
    required void Function(void Function()) setModalState,
  }) async {
    if (value.isEmpty || price <= 0) {
      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
        content: Text('يرجى إدخال المعرف والسعر'),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (value.length > 24) {
      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
        content: Text('المعرف طويل جداً — الحد الأقصى 24 رمزاً'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    final valueKey = royalIdKey(value);
    try {
      // منع التكرار داخل room_ids فقط — لا ارتباط مع معرفات البروفايل
      final dupValue = await _db
          .collection('room_ids')
          .where('value', isEqualTo: value)
          .limit(5)
          .get();
      final dupKey = await _db
          .collection('room_ids')
          .where('valueKey', isEqualTo: valueKey)
          .limit(5)
          .get();
      final hasConflict = [...dupValue.docs, ...dupKey.docs]
          .any((d) => d.id != existingId);
      if (hasConflict) {
        if (ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
            content: Text('هذا المعرف موجود بالفعل في متجر الغرف ⚠️'),
            backgroundColor: Colors.red,
          ));
        }
        return;
      }

      if (existingId != null) {
        await _db.collection('room_ids').doc(existingId).update({
          'price': price,
          'currencyType': currencyType,
          'category': category,
          if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        });
      } else {
        await _db.collection('room_ids').add({
          'value': value,
          'valueKey': valueKey,
          'imageUrl': imageUrl,
          'price': price,
          'currencyType': currencyType,
          'category': category,
          'showInStore': true,
          'isSold': false,
          'status': 'store',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      if (ctx.mounted) Navigator.pop(ctx);
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
          content: Text('خطأ: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ));
      }
    }
  }

  String _roomIdImageExtension(String name, String path) {
    var n = name;
    if (!n.contains('.')) {
      final parts = path.split('/');
      n = parts.isNotEmpty ? parts.last : '';
    }
    final ext = n.contains('.') ? n.split('.').last.toLowerCase() : '';
    const allowed = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif'};
    return allowed.contains(ext) ? ext : 'jpg';
  }

  String _roomIdImageContentType(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'bmp':
        return 'image/bmp';
      case 'heic':
      case 'heif':
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }

  Widget _buildLabel(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: TextStyle(
              color: goldColor.withValues(alpha: 0.7), fontSize: 12)));

  InputDecoration _inputDeco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none),
      );

  Widget _buildChoiceChip(
      String label, String value, String current, Function(String) onSelect) {
    bool selected = current == value;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
              color: selected ? Colors.black : Colors.white, fontSize: 12)),
      selected: selected,
      onSelected: (_) => onSelect(value),
      selectedColor: goldColor,
      backgroundColor: Colors.white.withValues(alpha: 0.05),
    );
  }
}
