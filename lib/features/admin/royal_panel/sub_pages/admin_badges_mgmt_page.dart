import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../../../services/media_uploader.dart';
import 'package:path/path.dart' as path;
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';
import 'package:royaldoor/services/notifications_service.dart';

class AdminBadgesMgmtPage extends StatefulWidget {
  const AdminBadgesMgmtPage({super.key});

  @override
  State<AdminBadgesMgmtPage> createState() => _AdminBadgesMgmtPageState();
}

class _AdminBadgesMgmtPageState extends State<AdminBadgesMgmtPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _nameController = TextEditingController();
  final _iconController = TextEditingController();
  final _priceController = TextEditingController();
  String _selectedCategory = 'badge';
  File? _selectedImage;
  bool _isUploading = false;

  void _addBadge() async {
    if (_nameController.text.isEmpty || _priceController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرجاء إكمال جميع الحقول')));
      return;
    }

    if (_selectedImage == null && _iconController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرجاء اختيار صورة أو إدخال رابط الشارة')));
      return;
    }

    setState(() => _isUploading = true);

    try {
      String? imageUrl;
      if (_selectedImage != null) {
        final extension = path.extension(_selectedImage!.path).toLowerCase();

        // إذا كانت الصورة GIF، نرفعها مباشرة بدون ضغط JPEG للحفاظ على الحركة
        if (extension == '.gif') {
          final ref = FirebaseStorage.instance
              .ref()
              .child('badges/${DateTime.now().millisecondsSinceEpoch}.gif');
          final uploadTask = await ref.putFile(
              _selectedImage!, SettableMetadata(contentType: 'image/gif'));
          imageUrl = await uploadTask.ref.getDownloadURL();
        } else {
          // الصور العادية نستخدم الرفع المضغوط لتوفير المساحة
          imageUrl = await MediaUploader.uploadCompressedImage(
            file: _selectedImage!,
            pathInStorage:
                'badges/${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
        }
      }

      await _db.collection('badges_templates').add({
        'name': _nameController.text,
        'icon': imageUrl ?? _iconController.text.trim(),
        'isImage': true,
        'isAnimated': imageUrl?.contains('.gif') ?? _iconController.text.contains('.gif'),
        'price': int.parse(_priceController.text),
        'category': _selectedCategory,
        'createdAt': FieldValue.serverTimestamp(),
      });

      _nameController.clear();
      _iconController.clear();
      _priceController.clear();
      setState(() {
        _selectedImage = null;
        _isUploading = false;
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
      }
    }
  }

  void _showAddDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A2E),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 20,
                right: 20,
                top: 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('إضافة شارة ملكية (تدعم GIF)',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: () async {
                      final picker = ImagePicker();
                      final pickedFile =
                          await picker.pickImage(source: ImageSource.gallery);
                      if (pickedFile != null) {
                        setModalState(() {
                          _selectedImage = File(pickedFile.path);
                        });
                      }
                    },
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.5)),
                      ),
                      child: _selectedImage != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: Image.file(_selectedImage!,
                                  fit: BoxFit.cover),
                            )
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_photo_alternate,
                                    color: Colors.amber, size: 40),
                                Text('صورة (JPG/GIF)',
                                    style: TextStyle(
                                        color: Colors.white54, fontSize: 12)),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                          labelText: 'اسم الشارة',
                          labelStyle: TextStyle(color: Colors.white70))),
                  TextField(
                      controller: _iconController,
                      decoration: const InputDecoration(
                        labelText: 'رابط الشارة',
                          labelStyle: TextStyle(color: Colors.white70))),
                  TextField(
                      controller: _priceController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'السعر (نجوم)',
                          labelStyle: TextStyle(color: Colors.white70))),
                  const SizedBox(height: 15),
                  DropdownButton<String>(
                    value: _selectedCategory,
                    dropdownColor: const Color(0xFF1A1A2E),
                    style: const TextStyle(color: Colors.amber),
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                          value: 'badge', child: Text('فخري (متجر)')),
                      DropdownMenuItem(
                          value: 'achievement', child: Text('إنجازات (وطنية)')),
                      DropdownMenuItem(
                          value: 'activity', child: Text('نشاط (تفاعل)')),
                    ],
                    onChanged: (val) =>
                        setModalState(() => _selectedCategory = val!),
                  ),
                  const SizedBox(height: 20),
                  _isUploading
                      ? const CircularProgressIndicator(color: Colors.amber)
                      : ElevatedButton(
                          onPressed: _addBadge,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber,
                              minimumSize: const Size(double.infinity, 45)),
                          child: const Text('حفظ الشارة',
                              style: TextStyle(color: Colors.black)),
                        ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) {
      setState(() => _selectedImage = null);
    });
  }

  void _showEditDialog(String badgeId, Map<String, dynamic> badge) {
    final nameController = TextEditingController(text: badge['name'] ?? '');
    final iconController = TextEditingController(
      text: badge['icon'] ?? '');
    final priceController =
        TextEditingController(text: (badge['price'] ?? 0).toString());
    String selectedCategory = badge['category'] ?? 'badge';
    File? selectedImage;
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A2E),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> updateBadge() async {
            if (nameController.text.isEmpty || priceController.text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('الرجاء إكمال جميع الحقول')));
              return;
            }

            if (selectedImage == null && iconController.text.trim().isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('الرجاء اختيار صورة أو إدخال رابط الشارة')));
              return;
            }

            setModalState(() => isUploading = true);
            try {
              String icon = badge['icon'] ?? '';
              bool isImage = badge['isImage'] == true;
              bool isAnimated = badge['isAnimated'] == true;

              if (selectedImage != null) {
                final extension = path.extension(selectedImage!.path).toLowerCase();
                if (extension == '.gif') {
                  final ref = FirebaseStorage.instance.ref().child(
                      'badges/${DateTime.now().millisecondsSinceEpoch}.gif');
                  final uploadTask = await ref.putFile(selectedImage!,
                      SettableMetadata(contentType: 'image/gif'));
                  icon = await uploadTask.ref.getDownloadURL();
                } else {
                  icon = await MediaUploader.uploadCompressedImage(
                    file: selectedImage!,
                    pathInStorage:
                        'badges/${DateTime.now().millisecondsSinceEpoch}.jpg',
                  );
                }
                isImage = true;
                isAnimated = icon.contains('.gif');
              } else {
                icon = iconController.text.trim();
                isImage = true;
                isAnimated = icon.contains('.gif');
              }

              await _db.collection('badges_templates').doc(badgeId).update({
                'name': nameController.text,
                'icon': icon,
                'isImage': isImage,
                'isAnimated': isAnimated,
                'price': int.parse(priceController.text),
                'category': selectedCategory,
                'updatedAt': FieldValue.serverTimestamp(),
              });
              if (context.mounted) Navigator.pop(context);
            } catch (e) {
              setModalState(() => isUploading = false);
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text('حدث خطأ: $e')));
              }
            }
          }

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 20,
                right: 20,
                top: 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('تعديل الشارة',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: () async {
                      final pickedFile = await ImagePicker()
                          .pickImage(source: ImageSource.gallery);
                      if (pickedFile != null) {
                        setModalState(() {
                          selectedImage = File(pickedFile.path);
                        });
                      }
                    },
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.5)),
                      ),
                      child: selectedImage != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: Image.file(selectedImage!, fit: BoxFit.cover),
                            )
                          : badge['isImage'] == true
                              ? SmartCachedImage(imageUrl: badge['icon'] ?? '')
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_photo_alternate,
                                        color: Colors.amber, size: 40),
                                    Text('استبدال الصورة',
                                        style: TextStyle(
                                            color: Colors.white54, fontSize: 12)),
                                  ],
                                ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                          labelText: 'اسم الشارة',
                          labelStyle: TextStyle(color: Colors.white70))),
                  TextField(
                      controller: iconController,
                      decoration: const InputDecoration(
                        labelText: 'رابط الشارة',
                          labelStyle: TextStyle(color: Colors.white70))),
                  TextField(
                      controller: priceController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'السعر (نجوم)',
                          labelStyle: TextStyle(color: Colors.white70))),
                  const SizedBox(height: 15),
                  DropdownButton<String>(
                    value: selectedCategory,
                    dropdownColor: const Color(0xFF1A1A2E),
                    style: const TextStyle(color: Colors.amber),
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                          value: 'badge', child: Text('فخري (متجر)')),
                      DropdownMenuItem(
                          value: 'achievement', child: Text('إنجازات (وطنية)')),
                      DropdownMenuItem(
                          value: 'activity', child: Text('نشاط (تفاعل)')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setModalState(() => selectedCategory = value);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  isUploading
                      ? const CircularProgressIndicator(color: Colors.amber)
                      : ElevatedButton(
                          onPressed: updateBadge,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber,
                              minimumSize: const Size(double.infinity, 45)),
                          child: const Text('حفظ التعديل',
                              style: TextStyle(color: Colors.black)),
                        ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      nameController.dispose();
      iconController.dispose();
      priceController.dispose();
    });
  }

  /// منح الشارة لعضو عبر Royal ID — تُضاف للمخزون وتُفعّل مباشرة
  void _showGrantDialog(String badgeId, Map<String, dynamic> badge) {
    final royalIdCtrl = TextEditingController();
    var busy = false;
    final itemName = (badge['name'] ?? 'شارة').toString();
    final icon = (badge['icon'] ?? '').toString();
    if (icon.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('هذه الشارة غير مكتملة (لا أيقونة)')));
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          title: Text('منح "$itemName" لعضو',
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
                        final userDoc = await NotificationsService
                            .findUserByRoyalId(royalIdCtrl.text);
                        if (userDoc == null) {
                          throw Exception('العضو غير موجود');
                        }
                        final uref = userDoc.reference;
                        final memberUid = userDoc.id;
                        final batch = _db.batch();
                        batch.set(
                          uref.collection('inventory').doc('badge_$badgeId'),
                          {
                            'type': 'badge',
                            'itemId': badgeId,
                            'name': itemName,
                            'icon': icon,
                            'imageUrl': '',
                            'isImage': badge['isImage'] == true,
                            'price': 0,
                            'grantedByAdmin': true,
                            'boughtAt': FieldValue.serverTimestamp(),
                          },
                        );
                        batch.update(uref, {'activeBadge': icon});
                        await batch.commit();
                        await NotificationsService.notifyRoyalGrant(
                          userId: memberUid,
                          title: 'شارة ملكية جديدة 🏅',
                          body:
                              'قام الديوان الملكي بمنحك شارة "$itemName" وتم تفعيلها في حسابك.',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم المنح والتفعيل ✅')));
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

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0A12),
        appBar: AppBar(
            title: const Text('إدارة الشارات المتحركة'),
            backgroundColor: const Color(0xFF1A1A2E)),
        floatingActionButton: FloatingActionButton(
            onPressed: _showAddDialog,
            backgroundColor: Colors.amber,
            child: const Icon(Icons.add, color: Colors.black)),
        body: StableStreamBuilder<QuerySnapshot>(
          stream: _db.collection('badges_templates').snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final badges = snapshot.data!.docs;
            return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 0.95, spacing: 10),
              padding: const EdgeInsets.all(12),
              itemCount: badges.length,
              itemBuilder: (context, index) {
                final badge = badges[index].data() as Map<String, dynamic>;
                final bool isImage = badge['isImage'] ?? false;
                final String iconData = badge['icon'] ?? '';

                return Card(
                  margin: EdgeInsets.zero,
                  color: Colors.white.withValues(alpha: 0.04),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Colors.white10)),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 52,
                          child: isImage
                              ? SmartCachedImage(
                                  imageUrl: iconData,
                                  fit: BoxFit.contain,
                                  placeholder: (context, url) =>
                                      const CircularProgressIndicator(
                                          strokeWidth: 2),
                                  errorWidget: (context, url, error) =>
                                      const Icon(Icons.error,
                                          color: Colors.red),
                                )
                              : Center(
                                  child: Text(iconData,
                                      style: const TextStyle(fontSize: 30)),
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(badge['name'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                        Text(
                            'السعر: ${badge['price']} | ${badge['category'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 10)),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(),
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.card_giftcard,
                                  color: Colors.greenAccent, size: 18),
                              tooltip: 'منح لعضو',
                              onPressed: () => _showGrantDialog(
                                  badges[index].id, badge),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(),
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.edit,
                                  color: Colors.amber, size: 18),
                              tooltip: 'تعديل الشارة',
                              onPressed: () => _showEditDialog(
                                  badges[index].id, badge),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(),
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.delete,
                                  color: Colors.redAccent, size: 18),
                              tooltip: 'حذف الشارة',
                              onPressed: () => _db
                                  .collection('badges_templates')
                                  .doc(badges[index].id)
                                  .delete(),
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
        ),
      ),
    );
  }
}
