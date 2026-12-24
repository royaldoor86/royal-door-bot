import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/reusable_widgets.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminRoomsPage extends StatefulWidget {
  const AdminRoomsPage({super.key});

  @override
  State<AdminRoomsPage> createState() => _AdminRoomsPageState();
}

class _AdminRoomsPageState extends State<AdminRoomsPage> {
  final _searchController = TextEditingController();
  String _searchText = "";
  bool _isSeeding = false;

  final Map<String, int> vipMicCounts = {
    "الفيروز ⚔️": 8,
    "الزمرد 🛡️": 10,
    "اللؤلؤ 🍎": 12,
    "الياقوت 🍎": 15,
    "الذهب 👑": 20,
    "البلاتين 👑": 25,
    "الماسي 👑": 30,
    "الملكي 👑": 35,
    "ROYALDOOR 👑": 40,
  };

  Future<void> _createVipRoomDialog() async {
    final nameCtrl = TextEditingController();
    final ownerIdCtrl = TextEditingController();
    String selectedRank = "الفيروز ⚔️";

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => AlertDialog(
          backgroundColor: AppTheme.backgroundBlack,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignTokens.borderRadiusXl2),
              side: BorderSide(
                  color: DesignTokens.primaryGold.withValues(alpha: 0.3))),
          title: const Text("إنشاء غرفة VIP ملكية 👑",
              style: TextStyle(
                  color: DesignTokens.primaryGold,
                  fontSize: DesignTokens.fontSizeBase,
                  fontWeight: DesignTokens.fontWeightBold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ownerIdCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                      labelText: "الآيدي القصير للمالك",
                      labelStyle: TextStyle(color: Colors.white54)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                      labelText: "اسم الغرفة",
                      labelStyle: TextStyle(color: Colors.white54)),
                ),
                const SizedBox(height: 20),
                const Text("اختر الرتبة الملكية (عدد المايكات):",
                    style: TextStyle(
                        color: DesignTokens.primaryGold, fontSize: 12)),
                DropdownButton<String>(
                  value: selectedRank,
                  dropdownColor: AppTheme.primaryWarm,
                  isExpanded: true,
                  items: vipMicCounts.keys
                      .map((rank) => DropdownMenuItem(
                            value: rank,
                            child: Text("$rank (${vipMicCounts[rank]} مايك)",
                                style: const TextStyle(color: Colors.white)),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => selectedRank = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("إلغاء",
                    style: TextStyle(color: Colors.white54))),
            ElevatedButton(
              onPressed: () async {
                if (ownerIdCtrl.text.isEmpty || nameCtrl.text.isEmpty) return;
                int mics = vipMicCounts[selectedRank]!;

                try {
                  final ownerShortId = ownerIdCtrl.text.trim().toUpperCase();
                  final ownerQuery = await FirebaseFirestore.instance
                      .collection('users')
                      .where('shortId', isEqualTo: ownerShortId)
                      .limit(1)
                      .get();
                  if (ownerQuery.docs.isEmpty) {
                    throw 'لم يتم العثور على مالك بهذا الآيدي القصير';
                  }
                  final ownerDoc = ownerQuery.docs.first;
                  final ownerData = ownerDoc.data();
                  await FirebaseFirestore.instance.collection('rooms').add({
                    'name': nameCtrl.text.trim(),
                    'description': 'غرفة VIP ملكية - رتبة $selectedRank',
                    'ownerId': ownerDoc.id,
                    'creatorId': ownerDoc.id,
                    'ownerShortId': ownerData['shortId'] ?? ownerShortId,
                    'ownerName': ownerData['name'] ?? '',
                    'membersCount': 1,
                    'likedBy': [],
                    'isAdminRoom': false,
                    'isVipRoom': true,
                    'isVerified': true,
                    'isPrivate': false,
                    'micsCount': mics,
                    'maxSeats': mics,
                    'micMode': mics == 8 ? '4-4' : 'grid',
                    'micLayoutPattern': 'grid',
                    'vipRank': selectedRank,
                    'image': 'assets/rooms/room_party.jpg',
                    'createdAt': FieldValue.serverTimestamp(),
                  });
                  if (!modalCtx.mounted) return;
                  Navigator.of(modalCtx).pop();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("تم إنشاء غرفة بنجاح ✅")));
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text("خطأ: $e"), backgroundColor: Colors.red));
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: DesignTokens.primaryGold,
                  foregroundColor: Colors.black),
              child: const Text("تفعيل وإنشاء"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _seedTenRooms() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _isSeeding = true);
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (int i = 1; i <= 10; i++) {
        final roomRef = FirebaseFirestore.instance.collection('rooms').doc();
        batch.set(roomRef, {
          'name': "غرفة رويال دور الملكية $i",
          'description': 'أهلاً بكم في عالم رويال دور الراقي',
          'ownerId': uid,
          'creatorId': uid,
          'membersCount': 1,
          'likedBy': [],
          'isAdminRoom': true,
          'isPrivate': false,
          'image': 'assets/rooms/room_$i.png',
          'micsCount': 10,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("تم إنشاء 10 غرف ملكية بنجاح ✅"),
          backgroundColor: Colors.green));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("فشل الإنشاء: $e"), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isSeeding = false);
    }
  }

  Future<void> _deleteRoom(String roomId, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.backgroundBlack,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("حذف الغرفة نهائياً",
            style: TextStyle(color: Colors.redAccent)),
        content: Text("هل أنت متأكد من حذف غرفة '$name'؟",
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("إلغاء")),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text("حذف")),
        ],
      ),
    );
    if (confirm == true) {
      await FirebaseFirestore.instance.collection('rooms').doc(roomId).delete();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("تم حذف الغرفة")));
    }
  }

  Future<void> _setRoomPassword(String roomId) async {
    final passController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.backgroundBlack,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("تعيين رقم سري للغرفة",
            style: TextStyle(color: DesignTokens.primaryGold)),
        content: TextField(
            controller: passController,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
                hintText: "اتركه فارغاً لإلغاء القفل",
                hintStyle: TextStyle(color: Colors.white24))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("إلغاء")),
          ElevatedButton(
              onPressed: () async {
                await FirebaseFirestore.instance
                    .collection('rooms')
                    .doc(roomId)
                    .update({
                  'password': passController.text.trim().isEmpty
                      ? null
                      : passController.text.trim(),
                  'isPrivate': passController.text.trim().isNotEmpty,
                });
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
              },
              child: const Text("حفظ")),
        ],
      ),
    );
  }

  Future<void> _manageMics(String roomId, int currentMics) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.backgroundBlack,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("إدارة المايكات",
            style: TextStyle(color: DesignTokens.primaryGold)),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
                icon: const Icon(Icons.remove_circle, color: Colors.red),
                onPressed: () async {
                  if (currentMics > 8) {
                    await FirebaseFirestore.instance
                        .collection('rooms')
                        .doc(roomId)
                        .update({
                      'micsCount': currentMics - 1,
                      'maxSeats': currentMics - 1,
                    });
                  }
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                }),
            Text("$currentMics مايك",
                style: const TextStyle(
                    color: DesignTokens.primaryGold,
                    fontSize: DesignTokens.fontSizeLg,
                    fontWeight: DesignTokens.fontWeightBold)),
            IconButton(
                icon: const Icon(Icons.add_circle, color: Colors.green),
                onPressed: () async {
                  if (currentMics >= 40) return;
                  await FirebaseFirestore.instance
                      .collection('rooms')
                      .doc(roomId)
                      .update({
                    'micsCount': currentMics + 1,
                    'maxSeats': currentMics + 1,
                  });
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                }),
          ],
        ),
      ),
    );
  }

  Future<void> _manageVipRanksDialog() async {
    final nameCtrl = TextEditingController();
    final levelCtrl = TextEditingController();
    final micsCtrl = TextEditingController();
    final friendsCtrl = TextEditingController();
    bool gold = false;
    bool priority = false;

    await showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (c, setModal) => AlertDialog(
                  backgroundColor: AppTheme.backgroundBlack,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  title: const Text('إدارة رتب VIP',
                      style: TextStyle(color: DesignTokens.primaryGold)),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: nameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                            labelText: 'اسم الرتبة',
                            labelStyle: TextStyle(color: Colors.white54))),
                    TextField(
                        controller: levelCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                            labelText: 'النقطة (مثال: 75)',
                            labelStyle: TextStyle(color: Colors.white54)),
                        keyboardType: TextInputType.number),
                    TextField(
                        controller: micsCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                            labelText: 'عدد المايكات',
                            labelStyle: TextStyle(color: Colors.white54)),
                        keyboardType: TextInputType.number),
                    TextField(
                        controller: friendsCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                            labelText: 'سقف الأصدقاء',
                            labelStyle: TextStyle(color: Colors.white54)),
                        keyboardType: TextInputType.number),
                    CheckboxListTile(
                        value: gold,
                        onChanged: (v) => setModal(() => gold = v ?? false),
                        title: const Text('شارة ذهبية',
                            style: TextStyle(color: Colors.white))),
                    CheckboxListTile(
                        value: priority,
                        onChanged: (v) => setModal(() => priority = v ?? false),
                        title: const Text('أولوية الظهور',
                            style: TextStyle(color: Colors.white))),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    ElevatedButton(
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) return;
                          final lvl = int.tryParse(levelCtrl.text.trim()) ?? 0;
                          final mics = int.tryParse(micsCtrl.text.trim()) ?? 0;
                          final friends =
                              int.tryParse(friendsCtrl.text.trim()) ?? 0;
                          await FirebaseFirestore.instance
                              .collection('vip_ranks')
                              .doc(name)
                              .set({
                            'name': name,
                            'level': lvl,
                            'mics': mics,
                            'friends': friends,
                            'goldBadge': gold,
                            'priority': priority
                          });
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم حفظ الرتبة')));
                        },
                        child: const Text('حفظ'))
                  ],
                )));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundBlack,
      appBar: AppBar(
        title: const Text('إدارة الغرف الملكية',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: DesignTokens.neutralWhite),
                    decoration: InputDecoration(
                      hintText: "بحث عن غرفة...",
                      hintStyle: const TextStyle(color: Colors.white24),
                      prefixIcon: const Icon(Icons.search,
                          color: DesignTokens.primaryGold),
                      filled: true,
                      fillColor: DesignTokens.neutralWhite
                          .withValues(alpha: DesignTokens.opacityGlass),
                      border: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(
                              Radius.circular(DesignTokens.borderRadiusLg)),
                          borderSide: BorderSide.none),
                    ),
                    onChanged: (v) =>
                        setState(() => _searchText = v.toLowerCase()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _createVipRoomDialog,
                  icon: const Icon(Icons.stars,
                      color: DesignTokens.primaryGold, size: 28),
                  tooltip: "إنشاء غرفة VIP ملكية",
                ),
                IconButton(
                    onPressed: _manageVipRanksDialog,
                    icon: const Icon(Icons.rule_folder,
                        color: DesignTokens.primaryGold),
                    tooltip: 'إدارة رتب VIP'),
                _isSeeding
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: DesignTokens.primaryGold))
                    : IconButton(
                        onPressed: _seedTenRooms,
                        icon: const Icon(Icons.auto_awesome,
                            color: DesignTokens.primaryGold),
                        tooltip: "إنشاء 10 غرف تلقائية"),
              ],
            ),
          ),
          Expanded(
            child: StableStreamBuilder<QuerySnapshot>(
              stream:
                  FirebaseFirestore.instance.collection('rooms').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const RoyalLoadingIndicator();
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                      child: Text("لا توجد غرف حالياً",
                          style: TextStyle(color: Colors.white54)));
                }

                var docs = snapshot.data!.docs;
                if (_searchText.isNotEmpty) {
                  docs = docs
                      .where((doc) =>
                          (doc['name'] ?? '')
                              .toString()
                              .toLowerCase()
                              .contains(_searchText) ||
                          doc.id.toLowerCase().contains(_searchText))
                      .toList();
                }

                return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.0, spacing: 10),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final id = docs[index].id;
                    final bool isClosed = data['isClosed'] ?? false;
                    final int mics = data['micsCount'] ?? 8;
                    final String? rank = data['vipRank'];

                    return Container(
                      decoration: BoxDecoration(
                        color: DesignTokens.neutralWhite.withValues(
                            alpha: DesignTokens.opacityGlass),
                        borderRadius: BorderRadius.circular(
                            DesignTokens.borderRadiusLg),
                        border: rank != null
                            ? Border.all(
                                color: DesignTokens.primaryGold
                                    .withValues(alpha: 0.3),
                                width: 1)
                            : Border.all(
                                color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 4, 0),
                            child: Row(
                              children: [
                                Icon(rank != null ? Icons.stars : Icons.mic,
                                    color: DesignTokens.primaryGold,
                                    size: 22),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(data['name'] ?? "غرفة",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12)),
                                      Text(
                                          rank != null
                                              ? "رتبة: $rank | مايكات: $mics"
                                              : "ID: $id | مايكات: $mics",
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 9)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(),
                                    padding: EdgeInsets.zero,
                                    icon: Icon(
                                        isClosed
                                            ? Icons.lock
                                            : Icons.lock_open,
                                        color: isClosed
                                            ? Colors.red
                                            : Colors.green,
                                        size: 18),
                                    onPressed: () =>
                                        FirebaseFirestore.instance
                                            .collection('rooms')
                                            .doc(id)
                                            .update(
                                                {'isClosed': !isClosed})),
                                IconButton(
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(Icons.delete,
                                        color: Colors.redAccent, size: 18),
                                    onPressed: () =>
                                        _deleteRoom(id, data['name'])),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 6),
                            child: Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceAround,
                              children: [
                                TextButton.icon(
                                    style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4)),
                                    icon: const Icon(Icons.password,
                                        size: 14,
                                        color: DesignTokens.primaryGold),
                                    label: const Text("رقم سري",
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.white70)),
                                    onPressed: () =>
                                        _setRoomPassword(id)),
                                TextButton.icon(
                                    style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4)),
                                    icon: const Icon(Icons.add_task,
                                        size: 14,
                                        color: DesignTokens.primaryGold),
                                    label: const Text("المايكات",
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.white70)),
                                    onPressed: () =>
                                        _manageMics(id, mics)),
                              ],
                            ),
                          )
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
