import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:io';
import '../../../../core/royal_id_key.dart';
import '../../../../services/notifications_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminSpecialIdsPage extends StatefulWidget {
  const AdminSpecialIdsPage({super.key});

  @override
  State<AdminSpecialIdsPage> createState() => _AdminSpecialIdsPageState();
}

class _AdminSpecialIdsPageState extends State<AdminSpecialIdsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  final Color bgColor = const Color(0xFF0A1F1C);
  final Color goldColor = const Color(0xFFD4AF37);

  // Manual Grant State
  final TextEditingController _userSearchCtrl = TextEditingController();
  final TextEditingController _newIdCtrl = TextEditingController();
  Map<String, dynamic>? _foundUser;
  String? _foundUserId;
  bool _isSearching = false;
  bool _isGranting = false;

  // Verification State
  final Map<String, Map<String, dynamic>> _verificationResults = {};
  final Set<String> _verifyingUsers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _userSearchCtrl.dispose();
    _newIdCtrl.dispose();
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
          title: Text('إدارة المعرفات الملكية',
              style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          centerTitle: true,
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: goldColor,
            labelColor: goldColor,
            unselectedLabelColor: Colors.white38,
            tabs: const [
              Tab(text: 'سوق المعرفات'),
              Tab(text: 'منح يدوي'),
              Tab(text: 'فحص الآيدي'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildStoreManagement(),
            _buildManualGrant(),
            _buildVerificationTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreManagement() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          child: ElevatedButton.icon(
            onPressed: () => _showAddIdDialog(),
            icon: const Icon(Icons.add_circle, color: Colors.black),
            label: const Text('إضافة آيدي مميز للمتجر',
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
                .collection('special_ids')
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
                      Icon(Icons.badge_outlined,
                          size: 100, color: goldColor.withValues(alpha: 0.2)),
                      const SizedBox(height: 20),
                      const Text('قائمة المعرفات فارغة حالياً',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 18)),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _seedInitialData,
                        child: Text('انقر هنا لتوليد معرفات تلقائية ✨',
                            style: TextStyle(color: goldColor)),
                      ),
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
    final royalId = data['royalId'] ?? data['value'] ?? '---';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: goldColor.withValues(alpha: 0.2)),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          const Icon(Icons.tag, color: Colors.amber, size: 26),
          const SizedBox(height: 6),
          Expanded(
            child: Center(
              child: Text(royalId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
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
          Text('الفئة: ${data['category']}',
              style: const TextStyle(color: Colors.white54, fontSize: 10)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.edit,
                    color: Colors.blueAccent, size: 18),
                onPressed: () => _editSpecialId(id, data),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.delete_forever,
                    color: Colors.redAccent, size: 18),
                onPressed: () =>
                    _db.collection('special_ids').doc(id).delete(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _editSpecialId(String id, Map<String, dynamic> data) {
    final priceController = TextEditingController(text: data['price']?.toString() ?? '');
    String category = data['category'] ?? 'ملكي';
    String currencyType = data['currencyType'] ?? 'stars';
    String imageUrl = data['imageUrl'] ?? '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('تعديل المعرف المميز',
              style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLabel('صورة المعرف المميز (GIF)'),
                Container(
                  width: double.infinity,
                  height: 150,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: goldColor.withValues(alpha: 0.3)),
                  ),
                  child: imageUrl.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SmartNetworkImage(imageUrl, fit: BoxFit.contain),
                        )
                      : Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.image_outlined,
                                  size: 50, color: goldColor.withValues(alpha: 0.5)),
                              const SizedBox(height: 8),
                              const Text('لم يتم اختيار صورة',
                                  style: TextStyle(color: Colors.white38)),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 15),
                ElevatedButton.icon(
                  onPressed: () async {
                    final pickedFile = await _picker.pickImage(source: ImageSource.gallery);
                    if (pickedFile != null) {
                      try {
                        final file = File(pickedFile.path);
                        final fileName = 'special_id_${DateTime.now().millisecondsSinceEpoch}.gif';
                        final ref = _storage.ref().child('special_ids').child(fileName);
                        final uploadTask = await ref.putFile(file);
                        final uploadedUrl = await uploadTask.ref.getDownloadURL();
                        if (mounted) {
                          setModalState(() {
                            imageUrl = uploadedUrl;
                          });
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('خطأ في الرفع: $e'), backgroundColor: Colors.red),
                          );
                        }
                      }
                    }
                  },
                  icon: const Icon(Icons.upload_file, color: Colors.black),
                  label: const Text('تغيير الصورة'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: goldColor,
                      foregroundColor: Colors.black),
                ),
                const SizedBox(height: 15),
                _buildLabel('نوع العملة للسعر'),
                Row(
                  children: [
                    Expanded(
                        child: _buildChoiceChip('نجوم', 'stars', currencyType,
                            (val) => setModalState(() => currencyType = val))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _buildChoiceChip(
                            'نقاط 🍎',
                            'points',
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
                    decoration: _inputDeco('أدخل القيمة الرقمية')),
                const SizedBox(height: 15),
                _buildLabel('الفئة الملكية'),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: category,
                      dropdownColor: const Color(0xFF1A1A2E),
                      isExpanded: true,
                      items: [
                        'مقترح',
                        'الأفضل',
                        'ملحمي',
                        'نادر',
                        'شائع',
                        'ملكي'
                      ]
                          .map((e) => DropdownMenuItem(
                              value: e,
                              child: Text(e,
                                  style: const TextStyle(color: Colors.white))))
                          .toList(),
                      onChanged: (v) => setModalState(() => category = v!),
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
                if (imageUrl.isNotEmpty && priceController.text.isNotEmpty) {
                  await _db.collection('special_ids').doc(id).update({
                    'imageUrl': imageUrl,
                    'price': int.parse(priceController.text),
                    'currencyType': currencyType,
                    'category': category,
                  });
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                } else {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('يرجى اختيار صورة وإدخال السعر'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: goldColor),
              child: const Text('حفظ التعديلات',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddIdDialog() {
    final priceController = TextEditingController();
    final idController = TextEditingController();
    String category = 'ملكي';
    String currencyType = 'stars';
    String? imageUrl;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('إضافة معرف مميز جديد',
              style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLabel('صورة المعرف المميز (GIF)'),
                Container(
                  width: double.infinity,
                  height: 150,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: goldColor.withValues(alpha: 0.3)),
                  ),
                  child: imageUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SmartNetworkImage(imageUrl!, fit: BoxFit.contain),
                        )
                      : Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.image_outlined,
                                  size: 50, color: goldColor.withValues(alpha: 0.5)),
                              const SizedBox(height: 8),
                              const Text('لم يتم اختيار صورة',
                                  style: TextStyle(color: Colors.white38)),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 15),
                ElevatedButton.icon(
                  onPressed: () async {
                    final pickedFile = await _picker.pickImage(source: ImageSource.gallery);
                    if (pickedFile != null) {
                      try {
                        final file = File(pickedFile.path);
                        final fileName = 'special_id_${DateTime.now().millisecondsSinceEpoch}.gif';
                        final ref = _storage.ref().child('special_ids').child(fileName);
                        final uploadTask = await ref.putFile(file);
                        final uploadedUrl = await uploadTask.ref.getDownloadURL();
                        if (mounted) {
                          setModalState(() {
                            imageUrl = uploadedUrl;
                          });
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('خطأ في الرفع: $e'), backgroundColor: Colors.red),
                          );
                        }
                      }
                    }
                  },
                  icon: const Icon(Icons.upload_file, color: Colors.black),
                  label: const Text('رفع صورة GIF'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: goldColor,
                      foregroundColor: Colors.black),
                ),
                const SizedBox(height: 15),
                _buildLabel('قيمة الآيدي (أي صيغة: أرقام، حروف، فواصل مثل 1-2 أو s&a)'),
                TextField(
                    controller: idController,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDeco('مثال: 1-2, 111_222, aaa-111, s&a')),
                const SizedBox(height: 15),
                _buildLabel('نوع العملة للسعر'),
                Row(
                  children: [
                    Expanded(
                        child: _buildChoiceChip('نجوم', 'stars', currencyType,
                            (val) => setModalState(() => currencyType = val))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _buildChoiceChip(
                            'نقاط 🍎',
                            'points',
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
                    decoration: _inputDeco('أدخل القيمة الرقمية')),
                const SizedBox(height: 15),
                _buildLabel('الفئة الملكية'),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: category,
                      dropdownColor: const Color(0xFF1A1A2E),
                      isExpanded: true,
                      items: [
                        'مقترح',
                        'الأفضل',
                        'ملحمي',
                        'نادر',
                        'شائع',
                        'ملكي'
                      ]
                          .map((e) => DropdownMenuItem(
                              value: e,
                              child: Text(e,
                                  style: const TextStyle(color: Colors.white))))
                          .toList(),
                      onChanged: (v) => setModalState(() => category = v!),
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
                final newId = idController.text.trim();
                if (newId.isNotEmpty &&
                    imageUrl != null &&
                    priceController.text.isNotEmpty) {
                  final idKey = royalIdKey(newId);
                  // منع التكرار: فحص النص الخام + المفتاح المطبّع + المتجر
                  final dupRoyal = await _db
                      .collection('users')
                      .where('royalId', isEqualTo: newId)
                      .limit(1)
                      .get();
                  final dupKey = await _db
                      .collection('users')
                      .where('royalIdKey', isEqualTo: idKey)
                      .limit(1)
                      .get();
                  final dupStore = await _db
                      .collection('special_ids')
                      .where('royalId', isEqualTo: newId)
                      .limit(1)
                      .get();
                  if (dupRoyal.docs.isNotEmpty ||
                      dupKey.docs.isNotEmpty ||
                      dupStore.docs.isNotEmpty) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                        content:
                            Text('هذا الآيدي مستخدم أو موجود في المتجر ⚠️'),
                        backgroundColor: Colors.red,
                      ));
                    }
                    return;
                  }
                  await _db.collection('special_ids').add({
                    'royalId': newId,
                    'royalIdKey': idKey,
                    'imageUrl': imageUrl,
                    'price': int.parse(priceController.text),
                    'currencyType': currencyType,
                    'category': category,
                    'showInStore': true,
                    'isSold': false,
                    'createdAt': FieldValue.serverTimestamp(),
                  });
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                } else {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('يرجى إدخال الآيدي واختيار صورة والسعر'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: goldColor),
              child: const Text('حفظ ونشر الآن',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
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

  Widget _buildManualGrant() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ابحث عن المستخدم أولاً',
              style: TextStyle(
                  color: goldColor, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _userSearchCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDeco('أدخل ID الملكي الحالي للمستخدم'),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _isSearching ? null : _searchUser,
                style: ElevatedButton.styleFrom(
                    backgroundColor: goldColor,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 15)),
                child: _isSearching
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.black))
                    : const Icon(Icons.search, color: Colors.black),
              ),
            ],
          ),
          if (_foundUser != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(15),
                  border:
                      Border.all(color: Colors.green.withValues(alpha: 0.3))),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundImage:
                        (_foundUser!['profilePic'] ?? '').isNotEmpty
                            ? NetworkImage(_foundUser!['profilePic'])
                            : null,
                    child: (_foundUser!['profilePic'] ?? '').isEmpty
                        ? const Icon(Icons.person)
                        : null,
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_foundUser!['name'] ?? 'مستخدم',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                        Text('ID الحالي: ${_foundUser!['royalId']}',
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                      onPressed: () => setState(() {
                            _foundUser = null;
                            _foundUserId = null;
                          }),
                      icon: const Icon(Icons.close, color: Colors.redAccent)),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Text('المعرف الملكي الجديد',
                style: TextStyle(
                    color: goldColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              controller: _newIdCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDeco('أدخل المعرف الجديد (مثال: 1, 100, VIP)'),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _isGranting ? null : _grantIdProcess,
              style: ElevatedButton.styleFrom(
                  backgroundColor: goldColor,
                  minimumSize: const Size(double.infinity, 55),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15))),
              child: _isGranting
                  ? const CircularProgressIndicator(color: Colors.black)
                  : const Text('تأكيد ومنح المعرف الآن مجاناً',
                      style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _searchUser() async {
    final query = _userSearchCtrl.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _foundUser = null;
      _foundUserId = null;
    });

    try {
      // 1. البحث بـ Royal ID
      var snap = await _db
          .collection('users')
          .where('royalId', isEqualTo: query)
          .get();

      // 2. إذا لم يجد، يبحث بالاسم
      if (snap.docs.isEmpty) {
        snap =
            await _db.collection('users').where('name', isEqualTo: query).get();
      }

      // 3. إذا لم يجد، يبحث بـ UID مباشر
      if (snap.docs.isEmpty && query.length > 20) {
        final doc = await _db.collection('users').doc(query).get();
        if (doc.exists) {
          setState(() {
            _foundUser = doc.data();
            _foundUserId = doc.id;
          });
          return;
        }
      }

      if (snap.docs.isNotEmpty) {
        setState(() {
          _foundUser = snap.docs.first.data();
          _foundUserId = snap.docs.first.id;
        });
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('عذراً، لم يتم العثور على مستخدم بهذا المعرف أو الاسم ❌'),
            backgroundColor: Colors.redAccent));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('خطأ في البحث: $e')));
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Future<void> _grantIdProcess() async {
    final newId = _newIdCtrl.text.trim();
    if (_foundUserId == null || newId.isEmpty) return;

    setState(() => _isGranting = true);
    try {
      final newIdKey = royalIdKey(newId);
      // Check if the new ID exists in special_ids store (نص خام + مفتاح مطبّع)
      final existingStoreId = await _db
          .collection('special_ids')
          .where('royalId', isEqualTo: newId)
          .get();
      final existingStoreKey = await _db
          .collection('special_ids')
          .where('royalIdKey', isEqualTo: newIdKey)
          .get();

      if (existingStoreId.docs.isNotEmpty ||
          existingStoreKey.docs.isNotEmpty) {
        throw 'هذا المعرف موجود في متجر الآيديات المميزة ⚠️';
      }

      // Check if the new ID is already used by another user
      // (نص خام + مفتاح مطبّع — يمنع تكرار مثل Abas_84 / abas_84)
      final existingIdCheck = await _db
          .collection('users')
          .where('royalId', isEqualTo: newId)
          .get();
      final existingKeyCheck = await _db
          .collection('users')
          .where('royalIdKey', isEqualTo: newIdKey)
          .get();
      final existingShortKeyCheck = await _db
          .collection('users')
          .where('shortIdKey', isEqualTo: newIdKey)
          .get();

      if (existingIdCheck.docs.isNotEmpty ||
          existingKeyCheck.docs.isNotEmpty ||
          existingShortKeyCheck.docs.isNotEmpty) {
        throw 'هذا المعرف مستخدم بالفعل من قبل مستخدم آخر ⚠️';
      }

      // Update the ID directly in Firestore
      await _db.collection('users').doc(_foundUserId).update({
        'royalId': newId,
        'shortId': newId,
        'royalIdKey': newIdKey,
        'shortIdKey': newIdKey,
        'royalIdUpdatedAt': FieldValue.serverTimestamp(),
      });

      await NotificationsService.notifyRoyalGrant(
        userId: _foundUserId!,
        title: 'معرف مميز جديد من الديوان الملكي 🏆',
        body: 'قام الديوان الملكي بمنحك المعرف المميز "$newId". تهانينا!',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم منح المعرف بنجاح 👑'),
            backgroundColor: Colors.green));
        setState(() {
          _foundUser = null;
          _foundUserId = null;
          _userSearchCtrl.clear();
          _newIdCtrl.clear();
        });
      }
    } catch (e) {
      debugPrint("Error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('خطأ: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5)));
      }
    } finally {
      if (mounted) setState(() => _isGranting = false);
    }
  }

  Future<void> _seedInitialData() async {
    await _db.collection('special_ids').add({
      'royalId': '777',
      'royalIdKey': royalIdKey('777'),
      'price': 5000,
      'currencyType': 'stars',
      'category': 'شائع',
      'showInStore': true,
      'isSold': false,
      'createdAt': FieldValue.serverTimestamp()
    });
    await _db.collection('special_ids').add({
      'royalId': 'ROYAL',
      'royalIdKey': royalIdKey('ROYAL'),
      'price': 20000,
      'currencyType': 'points',
      'category': 'ملكي',
      'showInStore': true,
      'isSold': false,
      'createdAt': FieldValue.serverTimestamp()
    });
  }

  Widget _buildVerificationTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton.icon(
            onPressed: () => _verifyAllUsers(),
            icon: const Icon(Icons.verified_user, color: Colors.black),
            label: const Text('فحص جميع المستخدمين',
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
                .collection('users')
                .where('royalIdAssignmentSource', isGreaterThanOrEqualTo: 'special_ids/')
                .where('royalIdAssignmentSource', isLessThanOrEqualTo: 'special_ids/\uf8ff')
                .orderBy('royalIdAssignedAt', descending: true)
                .limit(50)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return Center(child: CircularProgressIndicator(color: goldColor));
              }

              final users = snapshot.data!.docs;

              if (users.isEmpty) {
                return const Center(
                  child: Text('لا يوجد مستخدمين لديهم أرقام مميزة',
                      style: TextStyle(color: Colors.white38)),
                );
              }

              return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.3, spacing: 10),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: users.length,
                itemBuilder: (context, index) {
                  final userDoc = users[index];
                  final userId = userDoc.id;
                  final userData = userDoc.data() as Map<String, dynamic>;
                  final royalId = userData['royalId']?.toString() ?? '---';
                  final name = userData['name']?.toString() ?? 'مستخدم';
                  final isVerifying = _verifyingUsers.contains(userId);
                  final verificationResult = _verificationResults[userId];

                  return Card(
                    margin: EdgeInsets.zero,
                    color: const Color(0xFF1A1A2E),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor:
                                goldColor.withValues(alpha: 0.2),
                            child: Text(
                              royalId.substring(0, 1),
                              style: TextStyle(
                                  color: goldColor,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12)),
                                Text('ID: $royalId',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 10)),
                                if (verificationResult != null)
                                  Text(
                                    verificationResult['status'] == 'ok'
                                        ? '✅ سليم'
                                        : '❌ ${verificationResult['issue'] ?? 'مشكلة'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: verificationResult['status'] ==
                                              'ok'
                                          ? Colors.green
                                          : Colors.red,
                                      fontSize: 9,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          isVerifying
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: goldColor),
                                )
                              : ElevatedButton(
                                  onPressed: () => _verifyUser(userId),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: goldColor,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('افحص',
                                      style: TextStyle(
                                          color: Colors.black, fontSize: 11)),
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

  Future<void> _verifyUser(String userId) async {
    setState(() {
      _verifyingUsers.add(userId);
    });

    try {
      final callable = _functions.httpsCallable('verifyRoyalIdPersistence');
      final result = await callable.call({'targetUserId': userId});

      setState(() {
        _verificationResults[userId] = result.data as Map<String, dynamic>;
      });

      if (mounted) {
        final data = result.data as Map<String, dynamic>;
        if (data['status'] == 'error') {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('❌ ${data['issue']}\n${data['recommendation']}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('✅ المستخدم ${data['royalId']} سليم'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('خطأ في الفحص: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ));
      }
    } finally {
      setState(() {
        _verifyingUsers.remove(userId);
      });
    }
  }

  Future<void> _verifyAllUsers() async {
    final snapshot = await _db
        .collection('users')
        .where('royalIdAssignmentSource', isGreaterThanOrEqualTo: 'special_ids/')
        .where('royalIdAssignmentSource', isLessThanOrEqualTo: 'special_ids/\uf8ff')
        .get();

    for (final doc in snapshot.docs) {
      await _verifyUser(doc.id);
      await Future.delayed(const Duration(milliseconds: 500));
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('تم فحص ${snapshot.docs.length} مستخدم'),
        backgroundColor: goldColor,
        duration: const Duration(seconds: 2),
      ));
    }
  }
}
