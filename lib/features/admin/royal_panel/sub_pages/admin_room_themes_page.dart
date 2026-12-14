import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';

class AdminRoomThemesPage extends StatefulWidget {
  const AdminRoomThemesPage({super.key});

  @override
  State<AdminRoomThemesPage> createState() => _AdminRoomThemesPageState();
}

class _AdminRoomThemesPageState extends State<AdminRoomThemesPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _imageUrlController = TextEditingController();
  String _selectedCurrency = 'stars';
  String? _imageUrl;
  String _mediaType = 'static';

  String _normalizeCurrency(dynamic value) {
    return value == 'points' ? 'points' : 'stars';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickMedia() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'gif'],
    );
    if (result == null || result.files.single.path == null) return;

    final extension = result.files.single.extension?.toLowerCase() ?? 'jpg';
    setState(() => _mediaType = extension == 'gif' ? 'animated' : 'static');
    await _uploadMedia(File(result.files.single.path!), extension);
  }

  Future<void> _uploadMedia(File file, String extension) async {
    try {
      final contentType = extension == 'gif'
          ? 'image/gif'
          : extension == 'png'
              ? 'image/png'
              : 'image/jpeg';
      final fileName =
          'room_themes/${DateTime.now().millisecondsSinceEpoch}.$extension';
      final ref = _storage.ref().child(fileName);
      await ref.putFile(file, SettableMetadata(contentType: contentType));
      final url = await ref.getDownloadURL();
      setState(() {
        _imageUrl = url;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل رفع الصورة: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _addTheme() async {
    final imageUrl = _imageUrlController.text.trim().isNotEmpty
      ? _imageUrlController.text.trim()
      : _imageUrl;
    if (_nameController.text.isEmpty || imageUrl == null || imageUrl.isEmpty || _priceController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى ملء جميع الحقول'), backgroundColor: Colors.red),
      );
      return;
    }

    try {
        final savedMediaType = imageUrl.toLowerCase().split('?').first.endsWith('.gif')
            ? 'animated'
            : _mediaType;
      await _db.collection('room_themes').add({
        'name': _nameController.text,
        'imageUrl': imageUrl,
          'mediaType': savedMediaType,
        'price': double.parse(_priceController.text),
        'currencyType': _selectedCurrency,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'isActive': true,
      });

      _nameController.clear();
      _priceController.clear();
      _imageUrlController.clear();
      setState(() {
        _imageUrl = null;
        _mediaType = 'static';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إضافة الموضوع بنجاح ✅'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل إضافة الموضوع: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteTheme(String themeId) async {
    try {
      await _db.collection('room_themes').doc(themeId).delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف الموضوع بنجاح ✅'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل حذف الموضوع: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _editTheme(String themeId, Map<String, dynamic> currentData) async {
      final nameController = TextEditingController(text: currentData['name'] ?? '');
      final priceController = TextEditingController(text: (currentData['price'] ?? 0).toString());
      final imageUrlController = TextEditingController(text: currentData['imageUrl'] ?? '');
      String selectedCurrency = _normalizeCurrency(currentData['currencyType']);
      String? imageUrl = currentData['imageUrl'];
      String mediaType = currentData['mediaType'] == 'animated' ? 'animated' : 'static';

      return showDialog(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF042F2C),
            title: const Text('تعديل الموضوع', style: TextStyle(color: Color(0xFFC5A059))),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameController, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'اسم الموضوع')),
                  TextField(controller: priceController, keyboardType: TextInputType.number, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: 'السعر')),
                  TextField(
                    controller: imageUrlController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'رابط الصورة أو GIF'),
                    onChanged: (value) => setDialogState(() => imageUrl = value.trim()),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCurrency,
                    items: const [
                      DropdownMenuItem(value: 'stars', child: Text('نجوم')),
                      DropdownMenuItem(value: 'points', child: Text('نقاط')),
                    ],
                    onChanged: (value) => setDialogState(() => selectedCurrency = value!),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () async {
                      final result = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: ['jpg', 'jpeg', 'png', 'gif'],
                      );
                      if (result == null || result.files.single.path == null) return;
                      final extension = result.files.single.extension?.toLowerCase() ?? 'jpg';
                      await _uploadMedia(File(result.files.single.path!), extension);
                      if (!context.mounted) return;
                      setDialogState(() {
                        imageUrl = _imageUrl;
                        mediaType = extension == 'gif' ? 'animated' : 'static';
                        imageUrlController.text = _imageUrl ?? '';
                      });
                    },
                    child: Container(
                      height: 150,
                      color: Colors.white10,
                      child: imageUrl == null
                          ? const Center(child: Text('اختيار صورة ثابتة أو GIF متحرك', style: TextStyle(color: Color(0xFFC5A059))))
                          : Image.network(imageUrl!, fit: BoxFit.cover),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
              ElevatedButton(
                onPressed: () async {
                  final enteredImageUrl = imageUrlController.text.trim();
                  if (nameController.text.isEmpty || enteredImageUrl.isEmpty || priceController.text.isEmpty) return;
                  try {
                    final savedMediaType = enteredImageUrl.toLowerCase().split('?').first.endsWith('.gif') ? 'animated' : mediaType;
                    await _db.collection('room_themes').doc(themeId).update({
                      'name': nameController.text,
                      'imageUrl': enteredImageUrl,
                      'price': double.parse(priceController.text),
                      'currencyType': selectedCurrency,
                      'mediaType': savedMediaType,
                      'updatedAt': FieldValue.serverTimestamp(),
                    });
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تعديل الموضوع بنجاح ✅')));
                    Navigator.pop(context);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('فشل تعديل الموضوع: $e')));
                  }
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF021412),
        appBar: AppBar(
          backgroundColor: const Color(0xFF042F2C),
          title: const Text(
            'إدارة موضوعات الغرف',
            style: TextStyle(color: Color(0xFFC5A059), fontWeight: FontWeight.bold),
          ),
          iconTheme: const IconThemeData(color: Color(0xFFC5A059)),
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              _buildAddThemeForm(),
              const Divider(color: Color(0xFFC5A059), height: 1),
              _buildThemesList(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddThemeForm() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: const Color(0xFF042F2C),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'إضافة موضوع جديد',
            style: TextStyle(
              color: Color(0xFFC5A059),
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: 'اسم الموضوع',
              labelStyle: const TextStyle(color: Color(0xFFC5A059)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
            ),
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _priceController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'السعر',
              labelStyle: const TextStyle(color: Color(0xFFC5A059)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
            ),
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _imageUrlController,
            decoration: InputDecoration(
              labelText: 'رابط الصورة',
              labelStyle: const TextStyle(color: Color(0xFFC5A059)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
            ),
            style: const TextStyle(color: Colors.white),
            onChanged: (value) => setState(() => _imageUrl = value.trim()),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _selectedCurrency,
            decoration: InputDecoration(
              labelText: 'العملة',
              labelStyle: const TextStyle(color: Color(0xFFC5A059)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFC5A059)),
              ),
            ),
            dropdownColor: const Color(0xFF042F2C),
            style: const TextStyle(color: Colors.white),
            items: const [
              DropdownMenuItem(value: 'stars', child: Text('نجوم')),
              DropdownMenuItem(value: 'points', child: Text('نقاط')),
            ],
            onChanged: (value) {
              setState(() {
                _selectedCurrency = value!;
              });
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'الوسائط: صورة ثابتة أو صورة متحركة GIF',
            style: TextStyle(color: Color(0xFFC5A059), fontSize: 12),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: _pickMedia,
            child:Container(
              height: 150,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFC5A059)),
              ),
              child: _imageUrl != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(_imageUrl!, fit: BoxFit.cover),
                    )
                  : const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_photo_alternate, color: Color(0xFFC5A059), size: 40),
                          SizedBox(height: 8),
                          Text(
                            'اضغط لاختيار صورة ثابتة أو GIF متحرك',
                            style: TextStyle(color: Color(0xFFC5A059)),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _addTheme,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC5A059),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'إضافة الموضوع',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemesList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('room_themes').orderBy('createdAt', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFFC5A059)));
        }
        if (snapshot.hasError) {
          return Center(child: Text('خطأ: ${snapshot.error}', style: const TextStyle(color: Colors.red)));
        }
        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(
            child: Text('لا توجد موضوعات بعد', style: TextStyle(color: Color(0xFFC5A059))),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final String imageUrl = data['imageUrl'] ?? '';
            final String name = data['name'] ?? '';
            final double price = (data['price'] ?? 0).toDouble();
            final String currencyType = data['currencyType'] ?? 'stars';
            final bool isAnimated = data['mediaType'] == 'animated' ||
              imageUrl.toLowerCase().split('?').first.endsWith('.gif');

            return Card(
              color: const Color(0xFF042F2C),
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            imageUrl,
                            width: 80,
                            height: 80,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => Container(
                              width: 80,
                              height: 80,
                              color: Colors.white10,
                              child: const Icon(Icons.image, color: Colors.white24),
                            ),
                          ),
                        ),
                        if (isAnimated)
                          const Positioned(
                            right: 4,
                            bottom: 4,
                            child: Icon(Icons.gif_box, color: Colors.amber, size: 20),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Flexible(
                            child: Row(
                              children: [
                                Icon(
                                  currencyType == 'points' ? Icons.circle : Icons.stars_rounded,
                                  color: currencyType == 'points' ? Colors.cyan : Colors.amber,
                                  size: 16,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '$price ${currencyType == 'points' ? 'نقاط' : 'نجوم'}',
                                    style: const TextStyle(color: Color(0xFFC5A059)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          onPressed: () => _editTheme(docs[index].id, data),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteTheme(docs[index].id),
                        ),
                      ],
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
}
