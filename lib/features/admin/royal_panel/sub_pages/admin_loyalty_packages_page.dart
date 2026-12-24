import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminLoyaltyPackagesPage extends StatefulWidget {
  const AdminLoyaltyPackagesPage({super.key});

  @override
  State<AdminLoyaltyPackagesPage> createState() =>
      _AdminLoyaltyPackagesPageState();
}

class _AdminLoyaltyPackagesPageState extends State<AdminLoyaltyPackagesPage> {
  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _picker = ImagePicker();
  final _gold = const Color(0xFFD4AF37);
  final _background = const Color(0xFF071C1B);

  static const _royalPackages = <Map<String, Object>>[
    {'name': 'الدر', 'priceDinar': 25000, 'gems': 8333, 'dailyReward': 300, 'totalReward': 9009, 'color': '#FFD700'},
    {'name': 'المرجان', 'priceDinar': 50000, 'gems': 16666, 'dailyReward': 600, 'totalReward': 18018, 'color': '#EF4444'},
    {'name': 'العقيق', 'priceDinar': 100000, 'gems': 33333, 'dailyReward': 1201, 'totalReward': 36038, 'color': '#F97316'},
    {'name': 'الكريستال', 'priceDinar': 150000, 'gems': 50000, 'dailyReward': 1801, 'totalReward': 54058, 'color': '#06B6D4'},
    {'name': 'الزبرجد', 'priceDinar': 250000, 'gems': 83333, 'dailyReward': 3003, 'totalReward': 90097, 'color': '#10B981'},
    {'name': 'اللؤلؤ', 'priceDinar': 500000, 'gems': 166666, 'dailyReward': 6006, 'totalReward': 180195, 'color': '#3B82F6'},
    {'name': 'الفيروز', 'priceDinar': 750000, 'gems': 250000, 'dailyReward': 9009, 'totalReward': 270294, 'color': '#06B6D4'},
    {'name': 'الماس', 'priceDinar': 1000000, 'gems': 333333, 'dailyReward': 12013, 'totalReward': 360391, 'color': '#A855F7'},
    {'name': 'الزمرد', 'priceDinar': 1500000, 'gems': 500000, 'dailyReward': 18019, 'totalReward': 540588, 'color': '#10B981'},
    {'name': 'الياقوت', 'priceDinar': 2000000, 'gems': 666666, 'dailyReward': 24026, 'totalReward': 720783, 'color': '#EC4899'},
    {'name': 'الكوارتز', 'priceDinar': 75000, 'gems': 25000, 'dailyReward': 900, 'totalReward': 27029, 'color': '#FFD700'},
    {'name': 'الاوبال', 'priceDinar': 125000, 'gems': 41666, 'dailyReward': 1501, 'totalReward': 45048, 'color': '#EF4444'},
    {'name': 'العاج', 'priceDinar': 200000, 'gems': 66666, 'dailyReward': 2402, 'totalReward': 72077, 'color': '#F97316'},
    {'name': 'الكهرمان', 'priceDinar': 300000, 'gems': 100000, 'dailyReward': 3603, 'totalReward': 108117, 'color': '#06B6D4'},
    {'name': 'التورمالين', 'priceDinar': 400000, 'gems': 133333, 'dailyReward': 4805, 'totalReward': 144156, 'color': '#10B981'},
    {'name': 'الرضوي', 'priceDinar': 600000, 'gems': 200000, 'dailyReward': 7207, 'totalReward': 216235, 'color': '#3B82F6'},
    {'name': 'القمر', 'priceDinar': 850000, 'gems': 283333, 'dailyReward': 10211, 'totalReward': 306332, 'color': '#06B6D4'},
    {'name': 'اللازورد', 'priceDinar': 1250000, 'gems': 416666, 'dailyReward': 15016, 'totalReward': 450489, 'color': '#A855F7'},
    {'name': 'اللابرودايت', 'priceDinar': 1750000, 'gems': 583333, 'dailyReward': 21022, 'totalReward': 630685, 'color': '#10B981'},
  ];

  Future<void> _importRoyalPackages() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF102B29),
        title: Text('إضافة باقات الولاء الملكية',
            style: TextStyle(color: _gold, fontWeight: FontWeight.bold)),
        content: const Text(
          'سيتم إضافة الباقات بترتيب القائمة. إذا وُجدت باقة بالاسم نفسه فسيتم تحديثها بدل تكرارها.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('إضافة الباقات'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final existing = await _db.collection('loyalty_packages').get();
      final documentsByName = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final document in existing.docs) {
        final name = document.data()['name']?.toString();
        if (name != null) documentsByName.putIfAbsent(name, () => document);
      }

      final batch = _db.batch();
      var added = 0;
      var updated = 0;
      for (var index = 0; index < _royalPackages.length; index++) {
        final package = _royalPackages[index];
        final name = package['name']! as String;
        final oldDocument = documentsByName[name];
        final reference = oldDocument?.reference ??
            _db.collection('loyalty_packages').doc();
        final payload = <String, dynamic>{
          ...package,
          'percentage': 0,
          'durationDays': 30,
          'contentType': 'text',
          'text': 'باقة الولاء الملكية: $name',
          'imageUrl': null,
          'isActive': true,
          'sortOrder': index + 1,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (oldDocument == null) {
          payload['createdAt'] = FieldValue.serverTimestamp();
          added++;
        } else {
          updated++;
        }
        batch.set(reference, payload, SetOptions(merge: true));
      }
      await batch.commit();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('تمت إضافة $added باقة وتحديث $updated بالترتيب المطلوب.'),
        backgroundColor: Colors.green,
      ));
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('تعذر إضافة الباقات: ${error.message ?? error.code}'),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  Future<void> _openEditor(
      {DocumentSnapshot<Map<String, dynamic>>? existing}) async {
    final data = existing?.data() ?? {};
    final name = TextEditingController(text: data['name']?.toString());
    final gems = TextEditingController(
        text: (data['gems'] ?? data['points'])?.toString() ?? '500');
    final priceDinar = TextEditingController(
      text: data['priceDinar']?.toString() ??
        (((num.tryParse(gems.text) ?? 500) / 500) * 1500)
          .round()
          .toString());
    final daily = TextEditingController(
        text: (data['dailyReward'] ?? data['stars'])?.toString() ?? '1');
    final percentage = TextEditingController(
        text:
            (data['percentage'] ?? data['percentageBonus'])?.toString() ?? '');
    final total = TextEditingController(
        text: (data['totalReward'] ?? data['stars'])?.toString() ?? '30');
    const durationDays = 30;
    final text = TextEditingController(text: data['text']?.toString());
    String contentType = data['contentType'] == 'image' ? 'image' : 'text';
    String? imageUrl = data['imageUrl']?.toString();
    String selectedColor = data['color']?.toString() ?? '#FFD700';
    XFile? selectedImage;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF102B29),
          title: Text(
              existing == null ? 'إنشاء باقة الولاء' : 'تعديل باقة الولاء',
              style: TextStyle(color: _gold, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(name, 'اسم الباقة'),
                _field(gems, 'عدد الجواهر', number: true),
                _field(priceDinar, 'السعر بالدينار', number: true),
                _field(daily, 'عدد الهدايا اليومية', number: true),
                _field(percentage, 'النسبة المئوية - اختياري', number: true),
                _field(total, 'إجمالي المكافآت', number: true),
                _buildColorPicker(setDialogState, selectedColor,
                    (value) => selectedColor = value),
                DropdownButton<String>(
                  value: contentType,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF102B29),
                  style: const TextStyle(color: Colors.white),
                  underline: Container(height: 1, color: Colors.white24),
                  items: const [
                    DropdownMenuItem(value: 'text', child: Text('نص')),
                    DropdownMenuItem(value: 'image', child: Text('صورة')),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => contentType = value ?? 'text'),
                ),
                if (contentType == 'text')
                  _field(text, 'النص الذي يظهر داخل البطاقة', maxLines: 3),
                if (contentType == 'image') ...[
                  if (selectedImage != null || imageUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(selectedImage?.name ?? 'الصورة الحالية محددة',
                          style: const TextStyle(color: Colors.white70)),
                    ),
                  TextButton.icon(
                    onPressed: isSaving
                        ? null
                        : () async {
                            final image = await _picker.pickImage(
                                source: ImageSource.gallery, imageQuality: 85);
                            if (image != null && dialogContext.mounted) {
                              setDialogState(() => selectedImage = image);
                            }
                          },
                    icon: const Icon(Icons.photo_library, color: Colors.amber),
                    label: const Text('اختيار صورة من الاستوديو'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(content: Text('اسم الباقة مطلوب')),
                        );
                        return;
                      }
                      final parsedGems = num.tryParse(gems.text.trim());
                        final parsedPriceDinar =
                          num.tryParse(priceDinar.text.trim());
                      final parsedDaily = num.tryParse(daily.text.trim());
                      final parsedTotalInput = num.tryParse(total.text.trim());
                        final parsedPercentage = percentage.text.trim().isEmpty
                          ? 0
                          : num.tryParse(percentage.text.trim());
                      if (parsedGems == null ||
                          !parsedGems.isFinite ||
                          parsedGems <= 0 ||
                          parsedGems % 1 != 0 ||
                          parsedPriceDinar == null ||
                          !parsedPriceDinar.isFinite ||
                          parsedPriceDinar <= 0 ||
                          parsedPriceDinar % 1 != 0 ||
                          parsedDaily == null ||
                          !parsedDaily.isFinite ||
                          parsedDaily <= 0 ||
                            parsedPercentage == null ||
                            !parsedPercentage.isFinite ||
                            parsedPercentage < 0 ||
                            (total.text.trim().isNotEmpty &&
                              parsedTotalInput == null) ||
                          (parsedTotalInput != null &&
                              (!parsedTotalInput.isFinite ||
                                  parsedTotalInput < 0))) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content:
                                Text('تحقق من تكلفة الجواهر والهدية اليومية'),
                          ),
                        );
                        return;
                      }
                      final expectedTotal = parsedDaily * durationDays;
                      final savedTotal = parsedTotalInput != null &&
                              parsedTotalInput > 0
                          ? parsedTotalInput
                          : expectedTotal;
                      if (savedTotal < parsedDaily) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'الإجمالي يجب ألا يقل عن الهدية اليومية. سيُضاف فرق الإجمالي في الاستلام الأخير.',
                            ),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      try {
                        var savedImageUrl = imageUrl;
                        if (selectedImage != null) {
                          final ref = _storage.ref(
                              'loyalty_packages/${DateTime.now().millisecondsSinceEpoch}_${selectedImage!.name}');
                          await ref.putData(await selectedImage!.readAsBytes());
                          savedImageUrl = await ref.getDownloadURL();
                        }
                        final package = <String, dynamic>{
                          'name': name.text.trim(),
                          'gems': parsedGems,
                          'priceDinar': parsedPriceDinar,
                          'dailyReward': parsedDaily,
                          'percentage': parsedPercentage,
                          'totalReward': savedTotal,
                          'contentType': contentType,
                          'text':
                              contentType == 'text' ? text.text.trim() : null,
                          'imageUrl':
                              contentType == 'image' ? savedImageUrl : null,
                          'color': selectedColor,
                          'isActive': true,
                          'updatedAt': FieldValue.serverTimestamp(),
                        };
                        if (existing == null) {
                          package['createdAt'] = FieldValue.serverTimestamp();
                          package['sortOrder'] =
                              DateTime.now().millisecondsSinceEpoch;
                          await _db.collection('loyalty_packages').add(package);
                        } else {
                          await existing.reference.update(package);
                        }
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on FirebaseException catch (error) {
                        if (dialogContext.mounted) {
                          setDialogState(() => isSaving = false);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'تعذر حفظ الباقة: ${error.message ?? error.code}')),
                          );
                        }
                      } catch (error) {
                        if (dialogContext.mounted) {
                          setDialogState(() => isSaving = false);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(content: Text('تعذر حفظ الباقة: $error')),
                          );
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    gems.dispose();
    priceDinar.dispose();
    daily.dispose();
    percentage.dispose();
    total.dispose();
    text.dispose();
  }

  Widget _field(TextEditingController controller, String label,
      {bool number = false, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
            labelText: label,
            labelStyle: const TextStyle(color: Colors.white54)),
      ),
    );
  }

  Widget _buildColorPicker(
    StateSetter setDialogState,
    String selectedColor,
    ValueChanged<String> onChanged,
  ) {
    const colors = <String, Color>{
      '#FFD700': Color(0xFFFFD700),
      '#A855F7': Color(0xFFA855F7),
      '#3B82F6': Color(0xFF3B82F6),
      '#10B981': Color(0xFF10B981),
      '#EF4444': Color(0xFFEF4444),
      '#F97316': Color(0xFFF97316),
      '#EC4899': Color(0xFFEC4899),
      '#06B6D4': Color(0xFF06B6D4),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('لون الباقة وخصائصها',
              style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: colors.entries.map((entry) {
              final isSelected = selectedColor == entry.key;
              return GestureDetector(
                onTap: () => setDialogState(() => onChanged(entry.key)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: entry.value,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? Colors.white
                          : entry.value.withValues(alpha: 0.5),
                      width: isSelected ? 3 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                          color: entry.value.withValues(alpha: 0.5),
                          blurRadius: isSelected ? 10 : 3),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('إدارة الولاء الملكي', style: TextStyle(color: _gold)),
          actions: [
            IconButton(
              tooltip: 'إضافة باقات الصورة',
              onPressed: _importRoyalPackages,
              icon: const Icon(Icons.playlist_add_rounded,
                  color: Colors.amberAccent),
            ),
            IconButton(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add_circle, color: Colors.greenAccent))
          ],
        ),
        body: StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _db
              .collection('loyalty_packages')
              .orderBy('sortOrder')
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.data!.docs.isEmpty) {
              return const Center(
                  child: Text('لا توجد باقات ولاء بعد',
                      style: TextStyle(color: Colors.white54)));
            }
            return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.1, spacing: 10),
              padding: const EdgeInsets.all(16),
              itemCount: snapshot.data!.docs.length,
              itemBuilder: (context, index) {
                final doc = snapshot.data!.docs[index];
                final data = doc.data();
                return Card(
                  margin: EdgeInsets.zero,
                  color: Colors.white.withValues(alpha: 0.06),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        const Icon(Icons.workspace_premium,
                            color: Colors.amber, size: 34),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(data['name']?.toString() ?? 'باقة',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13)),
                              Text(
                                '${data['priceDinar'] ?? 0} د.ع • ${data['gems'] ?? data['points'] ?? 0} جوهرة',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 10),
                              ),
                              Text(
                                'يومياً ${data['dailyReward'] ?? 0} • المجموع ${data['totalReward'] ?? data['stars'] ?? 0}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 9),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(),
                                padding: EdgeInsets.zero,
                                onPressed: () =>
                                    _openEditor(existing: doc),
                                icon: const Icon(Icons.edit,
                                    color: Colors.lightBlueAccent,
                                    size: 18)),
                            IconButton(
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(),
                                padding: EdgeInsets.zero,
                                onPressed: () => doc.reference.delete(),
                                icon: const Icon(Icons.delete,
                                    color: Colors.redAccent, size: 18)),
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
