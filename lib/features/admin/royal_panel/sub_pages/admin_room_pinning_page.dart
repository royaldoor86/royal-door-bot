import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminRoomPinningPage extends StatefulWidget {
  const AdminRoomPinningPage({super.key});

  @override
  State<AdminRoomPinningPage> createState() => _AdminRoomPinningPageState();
}

class _AdminRoomPinningPageState extends State<AdminRoomPinningPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final Color bgColor = const Color(0xFF0A1F1C);
  final Color goldColor = const Color(0xFFD4AF37);

  // Pin Package State
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _durationCtrl = TextEditingController();
  final TextEditingController _priceGemsCtrl = TextEditingController();
  final TextEditingController _priceCoinsCtrl = TextEditingController();
  final TextEditingController _imageUrlCtrl = TextEditingController();
  String _selectedCurrency = 'points';
  bool _isActive = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleCtrl.dispose();
    _durationCtrl.dispose();
    _priceGemsCtrl.dispose();
    _priceCoinsCtrl.dispose();
    _imageUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('إدارة تثبيت الغرف',
              style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          centerTitle: true,
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: goldColor,
            labelColor: goldColor,
            unselectedLabelColor: Colors.white38,
            tabs: const [
              Tab(text: 'عروض التثبيت'),
              Tab(text: 'إضافة عرض'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildOffersList(),
            _buildAddOfferForm(),
          ],
        ),
      ),
    );
  }

  Widget _buildOffersList() {
    return StableStreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('pin_offers')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: Color(0xFFD4AF37)));
        }

        final offers = snapshot.data!.docs;

        if (offers.isEmpty) {
          return const Center(
            child: Text('لا توجد عروض تثبيت حالياً',
                style: TextStyle(color: Colors.white38)),
          );
        }

        return GridView.builder(
          gridDelegate:
              adminGridDelegate(context, childAspectRatio: 1.2, spacing: 10),
          padding: const EdgeInsets.all(16),
          itemCount: offers.length,
          itemBuilder: (context, index) {
            final offerDoc = offers[index];
            final offer = offerDoc.data() as Map<String, dynamic>;
            final isActive = offer['isActive'] ?? true;

            return Card(
              color: const Color(0xFF1A1A2E),
              margin: EdgeInsets.zero,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: isActive
                              ? goldColor.withValues(alpha: 0.2)
                              : Colors.grey.withValues(alpha: 0.2),
                          child: Icon(
                            Icons.push_pin_rounded,
                            color: isActive ? goldColor : Colors.grey,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            offer['title'] ?? 'عرض تثبيت',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Switch(
                          value: isActive,
                          onChanged: (value) =>
                              _toggleOffer(offerDoc.id, value),
                          activeThumbColor: goldColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                        'المدة: ${offer['durationDays'] ?? offer['duration']} يوم',
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 11)),
                    if (offer['priceGems'] != null && offer['priceGems'] > 0)
                      Text('السعر: ${offer['priceGems']} نقاط 🍎',
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 11)),
                    if (offer['priceCoins'] != null && offer['priceCoins'] > 0)
                      Text('السعر: ${offer['priceCoins']} نجوم 🪙',
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 11)),
                    const Spacer(),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.delete,
                            color: Colors.red, size: 18),
                        onPressed: () => _deleteOffer(offerDoc.id),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAddOfferForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLabel('عنوان العرض'),
          TextField(
            controller: _titleCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco('مثال: تثبيت أسبوع مميز'),
          ),
          const SizedBox(height: 15),
          _buildLabel('المدة بالأيام'),
          TextField(
            controller: _durationCtrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco('أدخل عدد الأيام'),
          ),
          const SizedBox(height: 15),
          _buildLabel('نوع العملة للسعر'),
          Row(
            children: [
              Expanded(
                  child: _buildChoiceChip('نجوم 🪙', 'stars', _selectedCurrency,
                      (val) => setState(() => _selectedCurrency = val))),
              const SizedBox(width: 10),
              Expanded(
                  child: _buildChoiceChip(
                      'نقاط 🍎',
                      'points',
                      _selectedCurrency,
                      (val) => setState(() => _selectedCurrency = val))),
            ],
          ),
          const SizedBox(height: 15),
          if (_selectedCurrency == 'points') ...[
            _buildLabel('السعر بالنقاط'),
            TextField(
              controller: _priceGemsCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDeco('أدخل السعر بالنقاط'),
            ),
            const SizedBox(height: 15),
          ],
          if (_selectedCurrency == 'stars') ...[
            _buildLabel('السعر بالنجوم'),
            TextField(
              controller: _priceCoinsCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDeco('أدخل السعر بالنجوم'),
            ),
            const SizedBox(height: 15),
          ],
          _buildLabel('رابط الصورة (اختياري)'),
          TextField(
            controller: _imageUrlCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco('أدخل رابط الصورة'),
          ),
          const SizedBox(height: 15),
          SwitchListTile(
            title: const Text('نشط', style: TextStyle(color: Colors.white)),
            subtitle: const Text('إظهار العرض في المتجر',
                style: TextStyle(color: Colors.white38)),
            value: _isActive,
            onChanged: (value) => setState(() => _isActive = value),
            activeThumbColor: goldColor,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _addOffer(),
              icon: const Icon(Icons.add_circle, color: Colors.black),
              label: const Text('إضافة العرض',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: goldColor,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
    );
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white38),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _buildChoiceChip(
      String label, String value, String selected, Function(String) onTap) {
    final isSelected = selected == value;
    return InkWell(
      onTap: () => onTap(value),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? goldColor : Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? goldColor : Colors.white38),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Future<void> _addOffer() async {
    if (_titleCtrl.text.isEmpty || _durationCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('يرجى ملء جميع الحقول المطلوبة'),
            backgroundColor: Colors.red),
      );
      return;
    }

    try {
      final duration = int.tryParse(_durationCtrl.text.trim());
      final price = int.tryParse(
          (_selectedCurrency == 'points' ? _priceGemsCtrl : _priceCoinsCtrl)
              .text
              .trim());
      if (duration == null || duration <= 0 || price == null || price < 0) {
        throw const FormatException('القيم المدخلة غير صحيحة');
      }

      await _db.collection('pin_offers').add({
        'title': _titleCtrl.text.trim(),
        'durationDays': duration,
        'duration': duration,
        'priceGems': _selectedCurrency == 'points' ? price : 0,
        'priceCoins': _selectedCurrency == 'stars' ? price : 0,
        'imageUrl': _imageUrlCtrl.text.trim(),
        'isActive': _isActive,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('تم إضافة العرض بنجاح'),
              backgroundColor: Colors.green),
        );
        _titleCtrl.clear();
        _durationCtrl.clear();
        _priceGemsCtrl.clear();
        _priceCoinsCtrl.clear();
        _imageUrlCtrl.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _toggleOffer(String offerId, bool isActive) async {
    try {
      await _db.collection('pin_offers').doc(offerId).update({
        'isActive': isActive,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteOffer(String offerId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title:
            const Text('حذف العرض', style: TextStyle(color: Color(0xFFD4AF37))),
        content: const Text('هل أنت متأكد من حذف هذا العرض؟',
            style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _db.collection('pin_offers').doc(offerId).delete();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('تم حذف العرض'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }
}
