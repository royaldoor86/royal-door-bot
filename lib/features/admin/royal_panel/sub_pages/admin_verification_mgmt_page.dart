import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminVerificationMgmtPage extends StatefulWidget {
  const AdminVerificationMgmtPage({super.key});

  @override
  State<AdminVerificationMgmtPage> createState() =>
      _AdminVerificationMgmtPageState();
}

class _AdminVerificationMgmtPageState extends State<AdminVerificationMgmtPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color primaryDark = const Color(0xFF0A1F1C);
  final Color accentGold = const Color(0xFFC5A059);

  static const verificationColors = <Map<String, dynamic>>[
    {'name': 'أزرق ملكي', 'value': '#FF2196F3', 'color': Color(0xFF2196F3)},
    {'name': 'ذهبي', 'value': '#FFFFC107', 'color': Color(0xFFFFC107)},
    {'name': 'أرجواني', 'value': '#FF9C27B0', 'color': Color(0xFF9C27B0)},
    {'name': 'أخضر زمردي', 'value': '#FF00A86B', 'color': Color(0xFF00A86B)},
    {'name': 'أحمر ملكي', 'value': '#FFE53935', 'color': Color(0xFFE53935)},
    {'name': 'وردي', 'value': '#FFE91E63', 'color': Color(0xFFE91E63)},
    {'name': 'سماوي', 'value': '#FF00ACC1', 'color': Color(0xFF00ACC1)},
    {'name': 'فضي', 'value': '#FFB0BEC5', 'color': Color(0xFFB0BEC5)},
  ];

  Color _parseColor(String? hex) {
    try {
      String cleanHex =
            (hex ?? verificationColors.first['value'] as String)
              .replaceAll('#', '')
              .replaceAll('0x', '');
      if (cleanHex.length == 6) cleanHex = 'FF$cleanHex';
      return Color(int.parse(cleanHex, radix: 16));
    } catch (_) {
      return const Color(0xFF2196F3);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: primaryDark,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('إدارة توثيق الحسابات',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          centerTitle: true,
        ),
        body: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: StableStreamBuilder<QuerySnapshot>(
                stream: _db.collection('verifications').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: CircularProgressIndicator(color: Colors.amber));
                  }
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) return _buildEmptyState();

                  return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.15, spacing: 10),
                    padding: const EdgeInsets.all(16),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      final id = docs[index].id;
                      return _buildVerificationCard(id, data);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Color(0xFF051211),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: ElevatedButton.icon(
        onPressed: () => _showAddDialog(),
        icon: const Icon(Icons.verified_user_rounded, color: Colors.black),
        label: const Text('إضافة حزمة توثيق جديدة',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: accentGold,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        ),
      ),
    );
  }

  Widget _buildVerificationCard(String id, Map<String, dynamic> data) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accentGold.withValues(alpha: 0.1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(Icons.verified, color: _parseColor(data['color']), size: 44),
            const SizedBox(height: 8),
            Expanded(
              child: Text(data['name'] ?? 'توثيق حساب',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ),
            Text('السعر: ${data['price']} نجوم',
                style: TextStyle(color: accentGold, fontSize: 12)),
            IconButton(
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.delete_outline,
                  color: Colors.redAccent, size: 20),
              onPressed: () => _deleteVerification(id),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteVerification(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('حذف التوثيق', style: TextStyle(color: Colors.white)),
        content: const Text('هل أنت متأكد من حذف هذه الحزمة؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('حذف', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirm == true) {
      await _db.collection('verifications').doc(id).delete();
    }
  }

  void _showAddDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    String selectedColor = verificationColors.first['value'] as String;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        title: Text('إنشاء حزمة توثيق',
            style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildLabel('اسم الحزمة (مثال: توثيق رويال)'),
              _buildField(nameCtrl, 'الاسم'),
              const SizedBox(height: 15),
              _buildLabel('السعر بالنجوم'),
              _buildField(priceCtrl, '0', isNumber: true),
              const SizedBox(height: 15),
              _buildLabel('اختر لون التوثيق'),
              StatefulBuilder(
                builder: (context, setColorState) => Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: verificationColors.map((option) {
                    final value = option['value'] as String;
                    final isSelected = selectedColor == value;
                    return InkWell(
                      onTap: () => setColorState(() => selectedColor = value),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: option['color'] as Color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: isSelected
                            ? const Icon(Icons.check, color: Colors.white)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),
              Builder(
                builder: (context) => Icon(
                  Icons.verified,
                  color: _parseColor(selectedColor),
                  size: 50,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white38))),
          ElevatedButton(
            onPressed: () async {
              final color = selectedColor;
              final existing = await _db.collection('verifications').get();
              if (existing.docs.length >= 10) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                      content: Text('يمكن إنشاء 10 ألوان توثيق فقط')));
                }
                return;
              }
              if (nameCtrl.text.isEmpty ||
                  priceCtrl.text.isEmpty ||
                  !_isValidColor(color)) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                      content: Text('أدخل الاسم والسعر ولون HEX صحيح')));
                }
                return;
              }
              await _db.collection('verifications').add({
                'name': nameCtrl.text.trim(),
                'price': int.tryParse(priceCtrl.text) ?? 0,
                'color': color,
                'isActive': true,
                'type': 'account_verification',
                'createdAt': FieldValue.serverTimestamp(),
              });
              if (!mounted) return;
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: accentGold, foregroundColor: Colors.black),
            child: const Text('حفظ ونشر'),
          ),
        ],
      ),
    );
  }

  bool _isValidColor(String value) {
    final hex = value.replaceFirst('#', '');
    return RegExp(r'^[0-9A-F]{6}([0-9A-F]{2})?$').hasMatch(hex);
  }

  Widget _buildLabel(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 5),
      child: Text(text,
          style: TextStyle(
              color: accentGold.withValues(alpha: 0.7), fontSize: 12)));

  Widget _buildField(TextEditingController ctrl, String hint,
      {bool isNumber = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_outlined,
              size: 80, color: accentGold.withValues(alpha: 0.1)),
          const SizedBox(height: 16),
          const Text('لا توجد حزم توثيق مضافة',
              style: TextStyle(color: Colors.white24, fontSize: 16)),
        ],
      ),
    );
  }
}
