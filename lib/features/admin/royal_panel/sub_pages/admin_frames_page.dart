import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../models/frame_model.dart';
import '../../../../services/storage_service.dart';
import '../../../../services/notifications_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminFramesPage extends StatefulWidget {
  const AdminFramesPage({super.key});

  @override
  State<AdminFramesPage> createState() => _AdminFramesPageState();
}

class _AdminFramesPageState extends State<AdminFramesPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color primaryEmerald = const Color(0xFF042F2C);
  final Color accentGold = const Color(0xFFC5A059);
  String? _selectedFrameId;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF021412),
        appBar: AppBar(
          backgroundColor: primaryEmerald,
          elevation: 0,
          title: Text('إدارة الإطارات الملكية',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          centerTitle: true,
        ),
        body: Column(
          children: [
            _buildAddHeader(),
            Expanded(
              child: StableStreamBuilder<QuerySnapshot>(
                stream: _db
                    .collection('frames')
                    .orderBy('isActive', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: CircularProgressIndicator(color: Colors.amber));
                  }
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) return _buildEmptyState();

                  return GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: adminGridDelegate(context,
                        childAspectRatio: 0.75, spacing: 15),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final frame = FrameModel.fromFirestore(docs[index]
                          as DocumentSnapshot<Map<String, dynamic>>);
                      return _buildFrameCard(frame);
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

  Widget _buildAddHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: primaryEmerald,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _showAddFrameDialog(),
              icon:
                  const Icon(Icons.add_photo_alternate_rounded, color: Colors.black),
              label: const Text('إضافة إطار ملكي جديد',
                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentGold,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape:
                    RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _showGrantFrameDialog(),
              icon: const Icon(Icons.card_giftcard, color: Colors.black),
              label: const Text('منح إطار',
                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape:
                    RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrameCard(FrameModel frame) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: accentGold.withValues(alpha: 0.1)),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: accentGold.withValues(alpha: 0.2), width: 1),
                    ),
                    child: ClipOval(
                      child: _buildFramePreview(frame),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(frame.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                Text('${frame.price} نقطة',
                    style: TextStyle(
                        color: accentGold,
                        fontSize: 13,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (frame.isAnimated)
                      const Icon(Icons.auto_awesome,
                          color: Colors.pinkAccent, size: 14),
                    if (frame.isFamilyFrame)
                      const Icon(Icons.castle,
                          color: Colors.cyanAccent, size: 14),
                    if (frame.minVipLevel != null)
                      Text(' VIP ${frame.minVipLevel}',
                          style: const TextStyle(
                              color: Colors.amber,
                              fontSize: 10,
                              fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: 5,
            right: 5,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit,
                      color: Colors.amber, size: 20),
                  onPressed: () => _showEditFrameDialog(frame),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_forever,
                      color: Colors.redAccent, size: 20),
                  onPressed: () => _deleteFrame(frame.id),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFramePreview(FrameModel frame) {
    final url = frame.imageUrl.toLowerCase().split('?').first;
    if (frame.format == 'json' || url.endsWith('.json')) {
      return Lottie.network(frame.imageUrl, fit: BoxFit.contain);
    }
    if (frame.format == 'svg' || url.endsWith('.svg')) {
      return SvgPicture.network(frame.imageUrl, fit: BoxFit.contain);
    }
    return SmartCachedImage(
      imageUrl: frame.imageUrl,
      fit: BoxFit.cover,
      errorWidget: (context, error, stackTrace) =>
          Icon(Icons.broken_image, color: accentGold.withValues(alpha: 0.3)),
    );
  }

  void _showAddFrameDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final linkCtrl = TextEditingController();
    dynamic selectedFile;
    String? selectedFileName;
    bool isAnimated = false;
    bool isProfileFrame = true;
    bool isFamilyFrame = false;
    int vipLevel = 0;
    String format = 'png';
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
              side: BorderSide(color: accentGold.withValues(alpha: 0.3))),
          title: Text('تخصيon إطار ملكي',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () async {
                      final result = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: ['png', 'gif', 'webp', 'json', 'svg'],
                          withData: kIsWeb);
                        if (result != null &&
                          (result.files.single.path != null ||
                            result.files.single.bytes != null)) {
                        final picked = result.files.single;
                        setModalState(() {
                          selectedFile = kIsWeb
                              ? XFile.fromData(picked.bytes!, name: picked.name)
                              : File(picked.path!);
                          selectedFileName = picked.name;
                          final extension = picked.extension?.toLowerCase();
                          if (extension != null &&
                              ['png', 'gif', 'webp', 'json', 'svg']
                                  .contains(extension)) {
                            format = extension;
                            isAnimated = extension == 'gif' || extension == 'webp' || extension == 'json';
                          }
                        });
                      }
                    },
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        shape: BoxShape.circle,
                        border: Border.all(color: accentGold, width: 1.5),
                        image: selectedFile is File
                            ? DecorationImage(
                            image: FileImage(selectedFile as File),
                                fit: BoxFit.cover)
                            : null,
                      ),
                        child: selectedFile == null
                          ? Icon(Icons.add_a_photo_rounded,
                            color: accentGold, size: 35)
                          : Icon(Icons.insert_drive_file,
                            color: accentGold, size: 35),
                    ),
                  ),
                ),
                    if (selectedFileName != null)
                      Text(selectedFileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontSize: 11)),
                const SizedBox(height: 20),
                _buildFieldLabel('اسم الإطار'),
                _buildRoyalTextField(
                    nameCtrl, 'مثال: إطار التنين الذهبي', Icons.edit),
                const SizedBox(height: 15),
                _buildFieldLabel('السعر بالنجوم'),
                _buildRoyalTextField(priceCtrl, '0', Icons.stars,
                    isNumber: true),
                const SizedBox(height: 15),
                _buildFieldLabel('رابط مباشر (اختياري)'),
                _buildRoyalTextField(linkCtrl, 'https://...', Icons.link),
                const SizedBox(height: 20),
                const Divider(color: Colors.white10),
                _buildOptionRow('إطار متحرك', isAnimated,
                    (v) => setModalState(() => isAnimated = v)),
                _buildOptionRow('إطار بروفايل', isProfileFrame,
                    (v) => setModalState(() => isProfileFrame = v)),
                _buildOptionRow('إطار عائلة', isFamilyFrame,
                    (v) => setModalState(() => isFamilyFrame = v)),
                const SizedBox(height: 10),
                Text('مستوى VIP الأدنى: $vipLevel',
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
                Slider(
                  value: vipLevel.toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  activeColor: accentGold,
                  onChanged: (v) => setModalState(() => vipLevel = v.toInt()),
                ),
                const SizedBox(height: 10),
                _buildFieldLabel('صيغة الملف'),
                Wrap(
                  alignment: WrapAlignment.spaceAround,
                  children: ['png', 'gif', 'webp', 'json', 'svg']
                      .map((f) => ChoiceChip(
                            label: Text(f),
                            selected: format == f,
                            onSelected: (s) => setModalState(() => format = f),
                            selectedColor: accentGold,
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء',
                    style: TextStyle(color: Colors.white38))),
            if (isLoading)
              const CircularProgressIndicator()
            else
              ElevatedButton(
                onPressed: () async {
                  if (nameCtrl.text.isEmpty ||
                      (selectedFile == null && linkCtrl.text.isEmpty)) {
                    return;
                  }
                  setModalState(() => isLoading = true);
                  try {
                    String finalUrl = linkCtrl.text;
                    if (selectedFile != null) {
                      finalUrl = await StorageService.uploadAvatarFrame(
                          nameCtrl.text, selectedFile!);
                    }
                    final detectedFormat = selectedFile != null
                      ? format
                      : FrameModel.getFormatFromUrl(finalUrl);
                    await _db.collection('frames').add({
                      'name': nameCtrl.text.trim(),
                      'imageUrl': finalUrl,
                      'price': int.parse(priceCtrl.text),
                      'isAnimated': isAnimated,
                      'isProfileFrame': isProfileFrame,
                      'isFamilyFrame': isFamilyFrame,
                      'minVipLevel': vipLevel,
                      'format': detectedFormat,
                      'sourceType': selectedFile != null ? 'upload' : 'link',
                      'isActive': true,
                      'createdAt': FieldValue.serverTimestamp(),
                    });
                    if (!mounted) return;
                    Navigator.pop(ctx);
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('خطأ: $e')));
                  } finally {
                    setModalState(() => isLoading = false);
                  }
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: accentGold, foregroundColor: Colors.black),
                child: const Text('حفظ ونشر الإطار',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 5),
      child: Text(text,
          style: TextStyle(
              color: accentGold.withValues(alpha: 0.7), fontSize: 12)));

  Widget _buildRoyalTextField(
      TextEditingController ctrl, String hint, IconData icon,
      {bool isNumber = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
        prefixIcon: Icon(icon, color: accentGold, size: 20),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildOptionRow(String title, bool val, Function(bool) onChanged) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title,
            style: const TextStyle(color: Colors.white70, fontSize: 14)),
        Switch(value: val, onChanged: onChanged, activeThumbColor: accentGold),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.person_pin_circle_outlined,
              size: 80, color: accentGold.withValues(alpha: 0.1)),
          const SizedBox(height: 16),
          const Text('لا توجد إطارات ملكية مضافة',
              style: TextStyle(color: Colors.white24, fontSize: 16)),
        ],
      ),
    );
  }

  void _deleteFrame(String frameId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('حذف الإطار',
            style: TextStyle(color: Colors.white)),
        content: const Text('هل أنت متأكد من حذف هذا الإطار؟',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () async {
              await _db.collection('frames').doc(frameId).delete();
              if (!mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم حذف الإطار بنجاح'), backgroundColor: Colors.green),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showEditFrameDialog(FrameModel frame) {
    final nameCtrl = TextEditingController(text: frame.name);
    final priceCtrl = TextEditingController(text: frame.price.toString());
    final linkCtrl = TextEditingController(text: frame.imageUrl);
    dynamic selectedFile;
    String? selectedFileName;
    bool isAnimated = frame.isAnimated;
    bool isProfileFrame = frame.isProfileFrame;
    bool isFamilyFrame = frame.isFamilyFrame;
    int vipLevel = frame.minVipLevel ?? 0;
    String format = frame.format;
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
              side: BorderSide(color: accentGold.withValues(alpha: 0.3))),
          title: Text('تعديل إطار ملكي',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () async {
                      final result = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: ['png', 'gif', 'webp', 'json', 'svg'],
                          withData: kIsWeb);
                        if (result != null &&
                          (result.files.single.path != null ||
                            result.files.single.bytes != null)) {
                        final picked = result.files.single;
                        setModalState(() {
                          selectedFile = kIsWeb
                              ? XFile.fromData(picked.bytes!, name: picked.name)
                              : File(picked.path!);
                          selectedFileName = picked.name;
                          final extension = picked.extension?.toLowerCase();
                          if (extension != null &&
                              ['png', 'gif', 'webp', 'json', 'svg']
                                  .contains(extension)) {
                            format = extension;
                            isAnimated = extension == 'gif' || extension == 'webp' || extension == 'json';
                          }
                        });
                      }
                    },
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        shape: BoxShape.circle,
                        border: Border.all(color: accentGold, width: 1.5),
                        image: selectedFile is File
                            ? DecorationImage(
                            image: FileImage(selectedFile as File),
                                fit: BoxFit.cover)
                            : DecorationImage(
                                image: CachedNetworkImageProvider(frame.imageUrl),
                                fit: BoxFit.cover),
                      ),
                        child: selectedFile == null
                          ? Icon(Icons.edit, color: accentGold, size: 35)
                          : Icon(Icons.insert_drive_file, color: accentGold, size: 35),
                    ),
                  ),
                ),
                    if (selectedFileName != null)
                      Text(selectedFileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontSize: 11)),
                const SizedBox(height: 20),
                _buildFieldLabel('اسم الإطار'),
                _buildRoyalTextField(
                    nameCtrl, 'مثال: إطار التنين الذهبي', Icons.edit),
                const SizedBox(height: 15),
                _buildFieldLabel('السعر بالنقاط'),
                _buildRoyalTextField(priceCtrl, '0', Icons.stars,
                    isNumber: true),
                const SizedBox(height: 15),
                _buildFieldLabel('رابط مباشر (اختياري)'),
                _buildRoyalTextField(linkCtrl, 'https://...', Icons.link),
                const SizedBox(height: 20),
                const Divider(color: Colors.white10),
                _buildOptionRow('إطار متحرك', isAnimated,
                    (v) => setModalState(() => isAnimated = v)),
                _buildOptionRow('إطار بروفايل', isProfileFrame,
                    (v) => setModalState(() => isProfileFrame = v)),
                _buildOptionRow('إطار عائلة', isFamilyFrame,
                    (v) => setModalState(() => isFamilyFrame = v)),
                const SizedBox(height: 10),
                Text('مستوى VIP الأدنى: $vipLevel',
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
                Slider(
                  value: vipLevel.toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  activeColor: accentGold,
                  onChanged: (v) => setModalState(() => vipLevel = v.toInt()),
                ),
                const SizedBox(height: 10),
                _buildFieldLabel('صيغة الملف'),
                Wrap(
                  alignment: WrapAlignment.spaceAround,
                  children: ['png', 'gif', 'webp', 'json', 'svg']
                      .map((f) => ChoiceChip(
                            label: Text(f),
                            selected: format == f,
                            onSelected: (s) => setModalState(() => format = f),
                            selectedColor: accentGold,
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء',
                    style: TextStyle(color: Colors.white38))),
            if (isLoading)
              const CircularProgressIndicator()
            else
              ElevatedButton(
                onPressed: () async {
                  if (nameCtrl.text.isEmpty) {
                    return;
                  }
                  setModalState(() => isLoading = true);
                  try {
                    String finalUrl = linkCtrl.text;
                    if (selectedFile != null) {
                      finalUrl = await StorageService.uploadAvatarFrame(
                          nameCtrl.text, selectedFile!);
                    } else if (linkCtrl.text.isEmpty) {
                      finalUrl = frame.imageUrl;
                    }
                    final detectedFormat = selectedFile != null
                      ? format
                      : FrameModel.getFormatFromUrl(finalUrl);
                    await _db.collection('frames').doc(frame.id).update({
                      'name': nameCtrl.text.trim(),
                      'imageUrl': finalUrl,
                      'price': int.parse(priceCtrl.text),
                      'isAnimated': isAnimated,
                      'isProfileFrame': isProfileFrame,
                      'isFamilyFrame': isFamilyFrame,
                      'minVipLevel': vipLevel,
                      'format': detectedFormat,
                      'sourceType': selectedFile != null ? 'upload' : 'link',
                    });
                    if (!mounted) return;
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم تعديل الإطار بنجاح'), backgroundColor: Colors.green),
                    );
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('خطأ: $e')));
                  } finally {
                    setModalState(() => isLoading = false);
                  }
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: accentGold, foregroundColor: Colors.black),
                child: const Text('حفظ التعديلات',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      ),
    );
  }

  void _showGrantFrameDialog() {
    final royalIdCtrl = TextEditingController();
    final frameQuery = _db.collection('frames').where('isActive', isEqualTo: true).snapshots();
    String? selectedFrameId;
    String? selectedFrameName;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
              side: BorderSide(color: accentGold.withValues(alpha: 0.3))),
          title: Text('منح إطار لمستخدم',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFieldLabel('المعرف الصغير (ID)'),
                _buildRoyalTextField(
                    royalIdCtrl, 'أدخل المعرف الصغير للمستخدم', Icons.person),
                const SizedBox(height: 20),
                const Divider(color: Colors.white10),
                _buildFieldLabel('اختر الإطار'),
                StableStreamBuilder<QuerySnapshot>(
                  stream: frameQuery,
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final frames = snapshot.data!.docs;
                    if (frames.isEmpty) {
                      return const Text('لا توجد إطارات متاحة',
                          style: TextStyle(color: Colors.white54));
                    }
                    return DropdownButton<String>(
                      hint: const Text('اختر إطار', style: TextStyle(color: Colors.white54)),
                      value: selectedFrameId,
                      dropdownColor: const Color(0xFF1A1A2E),
                      items: frames.map((doc) {
                        final frame = FrameModel.fromFirestore(doc as DocumentSnapshot<Map<String, dynamic>>);
                        return DropdownMenuItem<String>(
                          value: frame.id,
                          child: Text(frame.name, style: const TextStyle(color: Colors.white)),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setModalState(() {
                          selectedFrameId = value;
                          final frame = frames.firstWhere((doc) => doc.id == value);
                          selectedFrameName = frame['name'];
                        });
                      },
                    );
                  },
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
                if (royalIdCtrl.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('يرجى إدخال المعرف الصغير'), backgroundColor: Colors.red),
                  );
                  return;
                }
                if (selectedFrameId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('يرجى اختيار إطار'), backgroundColor: Colors.red),
                  );
                  return;
                }
                try {
                  // Search for user by royalId
                  final userQuery = await _db
                      .collection('users')
                      .where('royalId', isEqualTo: royalIdCtrl.text.trim())
                      .limit(1)
                      .get();
                  
                  if (userQuery.docs.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('المستخدم غير موجود'), backgroundColor: Colors.red),
                    );
                    return;
                  }
                  
                  final userDoc = userQuery.docs.first;
                  final userUid = userDoc.id;
                  
                  // Get frame details
                  final frameDoc = await _db.collection('frames').doc(selectedFrameId).get();
                  if (!frameDoc.exists) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('الإطار غير موجود'), backgroundColor: Colors.red),
                    );
                    return;
                  }
                  
                  final frameData = frameDoc.data()!;
                  
                  // Add frame to user's inventory
                  await _db.collection('users').doc(userUid)
                      .collection('inventory').add({
                    'type': 'frame',
                    'name': frameData['name'],
                    'imageUrl': frameData['imageUrl'],
                    'boughtAt': FieldValue.serverTimestamp(),
                    'grantedBy': 'admin',
                  });

                  await NotificationsService.notifyRoyalGrant(
                    userId: userUid,
                    title: 'منح ملكي جديد 🖼️',
                    body: 'قام الديوان الملكي بمنحك إطار "${frameData['name'] ?? 'إطار ملكي'}". يمكنك استخدامه من مظهرك.',
                  );

                  if (!mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم منح الإطار بنجاح للمستخدم'), backgroundColor: Colors.green),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: accentGold, foregroundColor: Colors.black),
              child: const Text('منح الإطار',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
