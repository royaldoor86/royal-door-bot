import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:video_compress/video_compress.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';
import 'package:royaldoor/services/effects/effects_admin_uploader.dart';
import 'package:royaldoor/services/effects/effects_admin_service.dart';
import 'package:royaldoor/services/effects/effects_manifest.dart';

class AdminGiftsPage extends StatefulWidget {
  final String initialPlacement; // 'room' or 'chat'
  const AdminGiftsPage({super.key, this.initialPlacement = 'room'});

  @override
  State<AdminGiftsPage> createState() => _AdminGiftsPageState();
}

class _AdminGiftsPageState extends State<AdminGiftsPage> {
  bool _isSaving = false;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();
  final TextEditingController _imageUrlCtrl = TextEditingController();

  String? _editingGiftId;
  String _currencyType = 'points';
  String _giftType = 'image'; // 'image', 'gif', 'video'
  String _thumbnailUrl = '';
  File? _selectedMediaFile;
  File? _selectedThumbnailFile;
  String? _pendingEffectId;
  int? _pendingEffectVersion;

  // الأقسام الجديدة
  final List<String> _categories = [
    'رويال',
    'نادي الأعضاء',
    'النشاط',
    'كلاسيكي'
  ];
  String _selectedCategory = 'كلاسيكي';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _imageUrlCtrl.dispose();
    super.dispose();
  }

  void _openGiftForm({Map<String, dynamic>? gift, String? id}) {
    _editingGiftId = id;
    _nameCtrl.text = gift?['name'] ?? '';
    _priceCtrl.text = gift?['price']?.toString() ?? '';
    _imageUrlCtrl.text = gift?['imageUrl'] ?? '';
    _thumbnailUrl = gift?['thumbnailUrl'] ?? '';
    _currencyType = gift?['currencyType'] ?? 'points';
    _giftType = gift?['giftType'] ?? 'image';
    _selectedCategory = gift?['category'] ?? 'كلاسيكي';
    _selectedMediaFile = null;
    _selectedThumbnailFile = null;
    _pendingEffectId = gift?['effectId']?.toString();
    _pendingEffectVersion = int.tryParse(
        '${gift?['effectVersion'] ?? gift?['version'] ?? ''}');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(builder: (context, setModalState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
              child: Container(
                decoration: const BoxDecoration(
                    color: Color(0xFF16002B),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(24))),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                              width: 50,
                              height: 5,
                              decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(10))),
                        ),
                        const SizedBox(height: 20),
                        Text(
                            _editingGiftId == null
                                ? "صنع هدية جديدة 🎁"
                                : "تعديل الهدية",
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 25),
                        _buildLabel("قسم الهدية (التصنيف)"),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _categories
                                .map((cat) => Padding(
                                      padding: const EdgeInsets.only(left: 8.0),
                                      child: _buildChoiceChip(
                                          cat,
                                          cat,
                                          _selectedCategory,
                                          (v) => setModalState(
                                              () => _selectedCategory = v)),
                                    ))
                                .toList(),
                          ),
                        ),
                        const SizedBox(height: 15),
                        _buildLabel("نوع الوسائط"),
                        Row(
                          children: [
                            _buildChoiceChip('صورة ثابتة', 'image', _giftType,
                                (v) => setModalState(() => _giftType = v)),
                            const SizedBox(width: 8),
                            _buildChoiceChip('فيديو MP4', 'video', _giftType,
                                (v) => setModalState(() => _giftType = v)),
                          ],
                        ),
                        const SizedBox(height: 15),
                        _buildLabel("نوع العملة"),
                        Row(
                          children: [
                            _buildChoiceChip(
                                'نقاط 🍎',
                                'points',
                                _currencyType,
                                (v) => setModalState(() => _currencyType = v)),
                            const SizedBox(width: 10),
                            _buildChoiceChip('نجوم', 'stars', _currencyType,
                                (v) => setModalState(() => _currencyType = v)),
                          ],
                        ),
                        const SizedBox(height: 20),
                        _buildTextField(
                            controller: _nameCtrl, label: "اسم الهدية"),
                        const SizedBox(height: 15),
                        _buildTextField(
                            controller: _priceCtrl,
                            label: "السعر",
                            keyboardType: TextInputType.number),
                        const SizedBox(height: 15),
                        _buildLabel("رابط ملف الهدية"),
                        Row(
                          children: [
                            Expanded(
                                child: _buildTextField(
                                    controller: _imageUrlCtrl,
                                    label: "الرابط")),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  _pickAndUploadFile(setModalState),
                              icon: const Icon(Icons.upload, size: 18),
                              label: const Text("رفع"),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.amber,
                                  foregroundColor: Colors.black),
                            ),
                          ],
                        ),
                        const SizedBox(height: 30),
                        _isSaving
                            ? const Center(
                                child: CircularProgressIndicator(
                                    color: Colors.amber))
                            : ElevatedButton(
                                onPressed: () => _saveGift(sheetContext),
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.amber,
                                    minimumSize:
                                        const Size(double.infinity, 50),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(15))),
                                child: Text(
                                    _editingGiftId == null
                                        ? "صنع ونشر الهدية"
                                        : "حفظ التعديلات",
                                    style: const TextStyle(
                                        color: Colors.black,
                                        fontWeight: FontWeight.bold)),
                              ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        });
      },
    );
  }

  Widget _buildLabel(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: const TextStyle(
              color: Colors.amber, fontSize: 13, fontWeight: FontWeight.bold)));

  Widget _buildChoiceChip(
      String label, String value, String current, Function(String) onSelect) {
    bool selected = current == value;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
              color: selected ? Colors.black : Colors.white, fontSize: 12)),
      selected: selected,
      onSelected: (_) => onSelect(value),
      selectedColor: Colors.amber,
      backgroundColor: Colors.white10,
    );
  }

  Widget _buildTextField(
      {required TextEditingController controller,
      required String label,
      TextInputType keyboardType = TextInputType.text}) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none),
      ),
    );
  }

  Future<void> _pickAndUploadFile(Function setModalState) async {
    final result = _giftType == 'video'
        ? await FilePicker.platform.pickFiles(
            type: FileType.custom,
            allowedExtensions: const ['mp4'],
          )
        : await FilePicker.platform.pickFiles(type: FileType.image);
    if (result == null) return;

    if (mounted) setState(() => _isSaving = true);
    try {
      final selectedFile = result.files.single;
      final filePath = selectedFile.path;
      if (filePath == null) throw Exception('تعذر قراءة الملف المحدد');
      if (_giftType == 'video' &&
          !selectedFile.name.toLowerCase().endsWith('.mp4')) {
        throw Exception('يجب اختيار فيديو بصيغة MP4 فقط');
      }
      final file = File(filePath);
      _selectedMediaFile = file;
      _selectedThumbnailFile = null;
      final ref = FirebaseStorage.instance
          .ref()
          .child("gifts/${DateTime.now().millisecondsSinceEpoch}");
      await ref.putFile(
        file,
        SettableMetadata(
          contentType: _giftType == 'video' ? 'video/mp4' : 'image/*',
        ),
      );
      final url = await ref.getDownloadURL();
      setModalState(() => _imageUrlCtrl.text = url);
      if (_giftType == 'video') {
        final thumbnail = await VideoCompress.getFileThumbnail(filePath, quality: 75);
        final thumbnailRef = FirebaseStorage.instance
            .ref()
            .child("gifts/thumbnails/${DateTime.now().millisecondsSinceEpoch}.jpg");
        await thumbnailRef.putFile(
          thumbnail,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        final thumbnailUrl = await thumbnailRef.getDownloadURL();
        setModalState(() => _thumbnailUrl = thumbnailUrl);
        _selectedThumbnailFile = thumbnail;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("خطأ في الرفع: $e")));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveGift(BuildContext sheetContext) async {
    if (_nameCtrl.text.isEmpty ||
        _priceCtrl.text.isEmpty ||
        _imageUrlCtrl.text.isEmpty) {
      return;
    }
    final data = {
      'name': _nameCtrl.text.trim(),
      'price': int.tryParse(_priceCtrl.text) ?? 0,
      'imageUrl': _imageUrlCtrl.text.trim(),
      'videoUrl': _giftType == 'video' ? _imageUrlCtrl.text.trim() : '',
      'thumbnailUrl': _giftType == 'video' ? _thumbnailUrl : '',
      'currencyType': _currencyType,
      'giftType': _giftType,
      'category': _selectedCategory, // الحقل الجديد
      'giftPlacement': widget.initialPlacement,
      'showInStore': widget.initialPlacement == 'room',
      'isActive': true,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final mediaFile = _selectedMediaFile;
    if (mediaFile != null) {
      try {
        final isVideo = _giftType == 'video';
        final effectId = _pendingEffectId ??
            _editingGiftId ??
            'gift_${DateTime.now().millisecondsSinceEpoch}';
        final version =
            _pendingEffectVersion == null ? 1 : _pendingEffectVersion! + 1;
        final formats = <String, EffectFormatAsset>{};
        final asset = await EffectsAdminUploader.instance.upload(
          effectId: effectId,
          version: version,
          file: mediaFile,
          formatKey:
              isVideo ? 'hd' : (_giftType == 'gif' ? 'animated' : 'poster'),
          mimeType: isVideo
              ? 'video/mp4'
              : (_giftType == 'gif' ? 'image/gif' : 'image/jpeg'),
          isVideo: isVideo,
          compress: _giftType != 'gif',
        );
        formats[isVideo ? 'hd' : 'poster'] = asset;
        final thumbFile = _selectedThumbnailFile;
        if (isVideo && thumbFile != null) {
          final poster = await EffectsAdminUploader.instance.upload(
            effectId: effectId,
            version: version,
            file: thumbFile,
            formatKey: 'poster',
            mimeType: 'image/jpeg',
            isVideo: false,
            compress: false,
          );
          formats['poster'] = poster;
        }
        await EffectsAdminUploader.instance.publish(
          effectId: effectId,
          version: version,
          formats: formats,
          kind: 'gift',
          extra: {
            'name': data['name'],
            'price': data['price'],
            'currencyType': _currencyType,
            'giftType': _giftType,
            'category': _selectedCategory,
          },
        );
        data['effectId'] = effectId;
        data['effectVersion'] = version;
        if (isVideo) {
          data['videoUrl'] = asset.downloadUrl;
          data['imageUrl'] = _thumbnailUrl.isNotEmpty
              ? _thumbnailUrl
              : asset.downloadUrl;
        } else {
          data['imageUrl'] = asset.downloadUrl;
          data['videoUrl'] = '';
        }
      } catch (e) {
        debugPrint('Effects upload failed, fallback to legacy urls: $e');
      }
    }
    try {
      if (_editingGiftId == null) {
        await FirebaseFirestore.instance.collection('gifts').add(data);
      } else {
        await FirebaseFirestore.instance
            .collection('gifts')
            .doc(_editingGiftId)
            .update(data);
      }
      if (sheetContext.mounted) {
        Navigator.pop(sheetContext);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("خطأ في الحفظ: $e")));
      }
    }
  }

  Future<void> _showEffectsStats() async {
    try {
      final stats = await EffectsAdminService.instance.fetchStats();
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFF16002B),
            title: const Text('إحصائيات المؤثرات',
                style: TextStyle(color: Colors.white)),
            content: SizedBox(
              width: double.maxFinite,
              child: stats.isEmpty
                  ? const Text('لا توجد مؤثرات منشورة',
                      style: TextStyle(color: Colors.white54))
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: stats.length,
                      separatorBuilder: (_, __) =>
                          const Divider(color: Colors.white10),
                      itemBuilder: (_, i) {
                        final s = stats[i];
                        final mb = s.sizeBytes / (1024 * 1024);
                        return ListTile(
                          dense: true,
                          title: Text(s.effectId,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13)),
                          subtitle: Text(
                              '${s.kind} • v${s.version} • ${mb.toStringAsFixed(2)} MB',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 11)),
                          trailing: Text(
                              'D${s.downloads} P${s.plays} F${s.failures}',
                              style: const TextStyle(
                                  color: Colors.amber, fontSize: 11)),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              )
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String title = widget.initialPlacement == 'room'
        ? "إدارة هدايا الغرف والماركت 👑"
        : "مصنع هدايا المحادثات 🎨";
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F0018),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.insights),
              tooltip: 'إحصائيات المؤثرات',
              onPressed: _showEffectsStats,
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openGiftForm(),
          backgroundColor: Colors.amber,
          icon: const Icon(Icons.add, color: Colors.black),
          label: const Text("صنع هدية",
              style:
                  TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        ),
        body: StableStreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('gifts')
              .orderBy('updatedAt', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(
                  child: CircularProgressIndicator(color: Colors.amber));
            }

            final allDocs = snapshot.data!.docs;
            final docs = allDocs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              final placement = data['giftPlacement'];
              if (widget.initialPlacement == 'room') {
                return placement == 'room' || placement == null;
              } else {
                return placement == 'chat';
              }
            }).toList();

            if (docs.isEmpty) {
              return const Center(
                  child: Text("لا توجد هدايا حالياً",
                      style: TextStyle(color: Colors.white54)));
            }

            return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 0.8, spacing: 12),
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final data = docs[index].data() as Map<String, dynamic>;
                final id = docs[index].id;
                return _buildGiftItem(id, data);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildGiftItem(String id, Map<String, dynamic> data) {
    final bool isVideo = data['giftType'] == 'video';
    return Container(
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05))),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(10)),
                child: isVideo
                    ? const Icon(Icons.videocam,
                        color: Colors.amber, size: 40)
                    : SmartNetworkImage(data['imageUrl'],
                        fit: BoxFit.contain,
                        errorBuilder: (c, e, s) => const Icon(
                            Icons.broken_image, color: Colors.white38)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(data['name'] ?? 'هدية',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                        Row(children: [
                          Text("${data['price']} ",
                              style: const TextStyle(
                                  color: Colors.amber, fontSize: 11)),
                          Icon(
                              data['currencyType'] == 'points'
                                  ? Icons.circle
                                  : Icons.stars,
                              size: 10,
                              color: Colors.amber)
                        ]),
                        Text("القسم: ${data['category'] ?? 'غير مصنف'}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 9)),
                      ],
                    ),
                  ),
                  IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.edit,
                          color: Colors.white70, size: 18),
                      onPressed: () => _openGiftForm(gift: data, id: id)),
                  IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.delete_forever,
                          color: Colors.redAccent, size: 18),
                      onPressed: () => FirebaseFirestore.instance
                          .collection('gifts')
                          .doc(id)
                          .delete()),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}
