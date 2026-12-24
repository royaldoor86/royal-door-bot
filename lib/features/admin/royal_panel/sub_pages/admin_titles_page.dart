import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import '../../../../services/media_uploader.dart';
import '../../../../services/notifications_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminTitlesPage extends StatefulWidget {
  const AdminTitlesPage({super.key});

  @override
  State<AdminTitlesPage> createState() => _AdminTitlesPageState();
}

class _AdminTitlesPageState extends State<AdminTitlesPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _imageUrlController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _recipientIdController = TextEditingController();
  String? _selectedGrantTitleId;
  bool _isGranting = false;
  bool _autoActivateGrantedTitle = false;

  @override
  void dispose() {
    _nameController.dispose();
    _imageUrlController.dispose();
    _priceController.dispose();
    _recipientIdController.dispose();
    super.dispose();
  }

  Future<void> _grantTitle() async {
    final titleId = _selectedGrantTitleId;
    final recipientId = _recipientIdController.text.trim();
    if (titleId == null || recipientId.isEmpty || _isGranting) return;

    setState(() => _isGranting = true);
    try {
      final titleSnapshot = await _db.collection('titles').doc(titleId).get();
      if (!titleSnapshot.exists) throw StateError('اللقب غير موجود');
      final title = titleSnapshot.data() ?? <String, dynamic>{};

      DocumentSnapshot<Map<String, dynamic>>? recipientSnapshot;
      final directMatch = await _db.collection('users').doc(recipientId).get();
      if (directMatch.exists) {
        recipientSnapshot = directMatch;
      } else {
        for (final field in ['royalId', 'shortId']) {
          final matches = await _db
              .collection('users')
              .where(field, isEqualTo: recipientId)
              .limit(1)
              .get();
          if (matches.docs.isNotEmpty) {
            recipientSnapshot = matches.docs.first;
            break;
          }
        }
      }

      if (recipientSnapshot == null || !recipientSnapshot.exists) {
        throw StateError('لم يتم العثور على مستخدم بهذا المعرف');
      }

      final recipientUid = recipientSnapshot.id;
      final inventoryRef = _db
          .collection('users')
          .doc(recipientUid)
          .collection('inventory')
          .doc(titleId);

      await _db.runTransaction((transaction) async {
        final inventorySnapshot = await transaction.get(inventoryRef);
        transaction.set(
            inventoryRef,
            {
              'type': 'title',
              'titleId': titleId,
              'name': title['name']?.toString() ?? 'لقب ملكي',
              'imageUrl': title['imageUrl']?.toString() ?? '',
              'price': 0,
              'source': 'admin_grant',
              'grantedBy': FirebaseAuth.instance.currentUser?.uid ?? '',
              'grantedAt': FieldValue.serverTimestamp(),
              if (!inventorySnapshot.exists)
                'boughtAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true));
        if (_autoActivateGrantedTitle) {
          transaction.update(recipientSnapshot!.reference, {
            'activeTitleId': titleId,
            'activeTitleName': title['name']?.toString() ?? 'لقب ملكي',
            'activeTitleImageUrl': title['imageUrl']?.toString() ?? '',
            'activeTitleUpdatedAt': FieldValue.serverTimestamp(),
          });
        }
      });

      final titleName = title['name']?.toString() ?? 'لقب ملكي';
      await NotificationsService.notifyRoyalGrant(
        userId: recipientUid,
        title: 'منح ملكي جديد 👑',
        body: _autoActivateGrantedTitle
            ? 'قام الديوان الملكي بمنحك لقب "$titleName" وتفعيله في ملفك.'
            : 'قام الديوان الملكي بمنحك لقب "$titleName". يمكنك تفعيله من مظهرك.',
      );

      _recipientIdController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_autoActivateGrantedTitle
              ? 'تم منح اللقب وتفعيله لدى ${recipientSnapshot.data()?['name'] ?? recipientId}'
              : 'تم منح اللقب إلى ${recipientSnapshot.data()?['name'] ?? recipientId}، وسيظهر كمقتنى ويمكن تفعيله من مظهري'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر منح اللقب: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGranting = false);
    }
  }

  void _showAddDialog() {
    _nameController.clear();
    _imageUrlController.clear();
    _priceController.clear();
    _showTitleEditor();
  }

  void _showEditDialog(String titleId, Map<String, dynamic> title) {
    _nameController.text = title['name']?.toString() ?? '';
    _imageUrlController.text = title['imageUrl']?.toString() ?? '';
    _priceController.text = (title['price'] ?? 0).toString();
    _showTitleEditor(titleId: titleId);
  }

  void _showTitleEditor({String? titleId}) {
    final initialImageUrl = _imageUrlController.text.trim();
    File? selectedImage;
    bool isSaving = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF171923),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> saveTitle() async {
            final name = _nameController.text.trim();
            final price = int.tryParse(_priceController.text.trim());
            if (name.isEmpty || price == null || price < 0) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('أدخل اسم اللقب وسعراً صحيحاً')));
              return;
            }
            if (selectedImage == null &&
                _imageUrlController.text.trim().isEmpty &&
                initialImageUrl.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('اختر صورة أو أدخل رابطها')));
              return;
            }

            setModalState(() => isSaving = true);
            try {
              var imageUrl = _imageUrlController.text.trim();
              if (imageUrl.isEmpty) imageUrl = initialImageUrl;
              if (selectedImage != null) {
                final extension =
                    path.extension(selectedImage!.path).toLowerCase();
                if (extension == '.gif') {
                  final ref = FirebaseStorage.instance.ref().child(
                      'titles/${DateTime.now().millisecondsSinceEpoch}.gif');
                  final upload = await ref.putFile(selectedImage!,
                      SettableMetadata(contentType: 'image/gif'));
                  imageUrl = await upload.ref.getDownloadURL();
                } else {
                  imageUrl = await MediaUploader.uploadCompressedImage(
                    file: selectedImage!,
                    pathInStorage:
                        'titles/${DateTime.now().millisecondsSinceEpoch}.jpg',
                  );
                }
              }

              final titleData = <String, dynamic>{
                'name': name,
                'imageUrl': imageUrl,
                'price': price,
                'isAnimated': imageUrl.toLowerCase().contains('.gif'),
                'isActive': true,
                'updatedAt': FieldValue.serverTimestamp(),
              };
              if (titleId == null) {
                titleData['createdAt'] = FieldValue.serverTimestamp();
                await _db.collection('titles').add(titleData);
              } else {
                await _db.collection('titles').doc(titleId).update(titleData);
              }
              _nameController.clear();
              _imageUrlController.clear();
              _priceController.clear();
              if (sheetContext.mounted) Navigator.pop(sheetContext);
            } catch (error) {
              setModalState(() => isSaving = false);
              if (context.mounted) {
                final details = error is FirebaseException
                    ? '${error.code}: ${error.message ?? ''}'
                    : error.toString();
                debugPrint('Title save failed: $details');
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('تعذرت إضافة اللقب: $details')));
              }
            }
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                        titleId == null
                            ? 'إضافة لقب إلى المتجر'
                            : 'تعديل اللقب',
                        style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 18),
                    InkWell(
                      onTap: () async {
                        final picked = await ImagePicker()
                            .pickImage(source: ImageSource.gallery);
                        if (picked != null) {
                          setModalState(
                              () => selectedImage = File(picked.path));
                        }
                      },
                      child: Container(
                        width: 110,
                        height: 90,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber)),
                        child: selectedImage != null
                            ? Image.file(selectedImage!, fit: BoxFit.contain)
                            : initialImageUrl.isNotEmpty
                                ? SmartCachedImage(
                                    imageUrl: initialImageUrl,
                                    fit: BoxFit.contain,
                                    errorWidget: (context, url, error) =>
                                        const Icon(Icons.broken_image,
                                            color: Colors.white54),
                                  )
                                : const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_photo_alternate,
                                          color: Colors.amber, size: 30),
                                      Text('صورة أو GIF',
                                          style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11)),
                                    ],
                                  ),
                      ),
                    ),
                    TextField(
                      controller: _nameController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'اسم اللقب'),
                    ),
                    TextField(
                      controller: _imageUrlController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                          labelText: 'رابط الصورة (اختياري)'),
                    ),
                    TextField(
                      controller: _priceController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration:
                          const InputDecoration(labelText: 'السعر بالنقاط'),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSaving ? null : saveTitle,
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.amber,
                            foregroundColor: Colors.black),
                        child: isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black))
                            : Text(titleId == null
                                ? 'حفظ اللقب'
                                : 'حفظ التعديلات'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteTitle(String titleId) async {
    await _db.collection('titles').doc(titleId).delete();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          backgroundColor: const Color(0xFF0A0A12),
          appBar: AppBar(
            title: const Text('إدارة الألقاب'),
            backgroundColor: const Color(0xFF171923),
            bottom: const TabBar(
              tabs: [
                Tab(text: 'الألقاب'),
                Tab(text: 'منح لقب'),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: _showAddDialog,
            backgroundColor: Colors.amber,
            child: const Icon(Icons.add, color: Colors.black),
          ),
          body: TabBarView(
            children: [
              _buildTitlesList(),
              _buildGrantTitleTab(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrantTitleTab() {
    return StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db
          .collection('titles')
          .where('isActive', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('تعذر تحميل قائمة الألقاب',
                style: TextStyle(color: Colors.white70)),
          );
        }
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }

        final titles = snapshot.data!.docs;
        if (titles.isEmpty) {
          return const Center(
            child: Text('لا توجد ألقاب مفعّلة للمنح',
                style: TextStyle(color: Colors.white54)),
          );
        }
        if (_selectedGrantTitleId != null &&
            !titles.any((title) => title.id == _selectedGrantTitleId)) {
          _selectedGrantTitleId = null;
        }

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'اختر اللقب وأدخل UID أو Royal ID للمستلم. سيظهر اللقب لديه كمقتنى مجاناً ويمكنه تفعيله من مظهري.',
              style: TextStyle(color: Colors.white70, height: 1.5),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _selectedGrantTitleId,
              dropdownColor: const Color(0xFF171923),
              decoration: const InputDecoration(
                labelText: 'اللقب',
                labelStyle: TextStyle(color: Colors.amber),
                border: OutlineInputBorder(),
              ),
              items: titles.map((title) {
                final data = title.data();
                return DropdownMenuItem<String>(
                  value: title.id,
                  child: Text(data['name']?.toString() ?? 'لقب بدون اسم'),
                );
              }).toList(),
              onChanged: (value) =>
                  setState(() => _selectedGrantTitleId = value),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _recipientIdController,
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'UID أو Royal ID للمستلم',
                labelStyle: TextStyle(color: Colors.white70),
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_search, color: Colors.amber),
              ),
            ),
            const SizedBox(height: 16),
            SwitchListTile.adaptive(
              value: _autoActivateGrantedTitle,
              onChanged: (value) =>
                  setState(() => _autoActivateGrantedTitle = value),
              activeThumbColor: Colors.amber,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'تفعيل اللقب تلقائياً لدى الشخص',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'إذا أوقفت هذا الخيار يبقى اللقب مقتنى ويمكن للمستخدم تفعيله لاحقاً من مظهري.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _isGranting || _selectedGrantTitleId == null
                  ? null
                  : _grantTitle,
              icon: _isGranting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.black),
                    )
                  : const Icon(Icons.card_giftcard),
              label: Text(_isGranting ? 'جارٍ المنح...' : 'منح اللقب'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTitlesList() {
    return StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db.collection('titles').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          final details = error is FirebaseException
              ? '${error.code}: ${error.message ?? ''}'
              : error.toString();
          debugPrint('Title list load failed: $details');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off,
                      color: Colors.redAccent, size: 36),
                  const SizedBox(height: 12),
                  const Text('تعذر تحميل الألقاب',
                      style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 6),
                  Text(details,
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 11)),
                  TextButton.icon(
                    onPressed: () => setState(() {}),
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.amber));
        }
        final titles = snapshot.data!.docs;
        if (titles.isEmpty) {
          return const Center(
              child: Text('لا توجد ألقاب',
                  style: TextStyle(color: Colors.white54)));
        }
        return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.0, spacing: 10),
          padding: const EdgeInsets.all(12),
          itemCount: titles.length,
          itemBuilder: (context, index) {
            final title = titles[index].data();
            final imageUrl = title['imageUrl']?.toString() ?? '';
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
                      height: 56,
                      child: Center(
                        child: imageUrl.isEmpty
                            ? const Icon(Icons.military_tech,
                                color: Colors.amber, size: 40)
                            : SmartCachedImage(
                                imageUrl: imageUrl,
                                width: 52,
                                height: 52,
                                fit: BoxFit.contain,
                                errorWidget: (context, url, error) =>
                                    const Icon(Icons.broken_image),
                              ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(title['name']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                    Text('${title['price'] ?? 0} نقطة',
                        style: const TextStyle(
                            color: Colors.amber, fontSize: 10)),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: EdgeInsets.zero,
                          tooltip: 'تعديل اللقب',
                          onPressed: () =>
                              _showEditDialog(titles[index].id, title),
                          icon: const Icon(Icons.edit_outlined,
                              color: Colors.amber, size: 18),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: EdgeInsets.zero,
                          tooltip: 'حذف اللقب',
                          onPressed: () => _deleteTitle(titles[index].id),
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.redAccent, size: 18),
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
