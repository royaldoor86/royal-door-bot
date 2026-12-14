import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../models/family_model.dart';
import '../../../../services/storage_service.dart';
import 'admin_family_badges_page.dart';
import 'admin_family_requests_page.dart';
import 'admin_family_store_page.dart';
// import 'admin_family_hand_ids_tab.dart'; // File not found

class AdminFamiliesPage extends StatefulWidget {
  const AdminFamiliesPage({super.key});

  @override
  State<AdminFamiliesPage> createState() => _AdminFamiliesPageState();
}

class _AdminFamiliesPageState extends State<AdminFamiliesPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final TextEditingController _searchController = TextEditingController();
  String _searchText = "";

  final Color primaryDark = const Color(0xFF0A1F1C);
  final Color accentGold = const Color(0xFFD4AF37);

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 8,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: primaryDark,
          appBar: AppBar(
            backgroundColor: const Color(0xFF051211),
            elevation: 0,
            title: Text('إدارة العائلات الملكية',
                style:
                    TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
            centerTitle: true,
            bottom: TabBar(
              isScrollable: true,
              indicatorColor: accentGold,
              labelColor: accentGold,
              unselectedLabelColor: Colors.white38,
              tabs: const [
                Tab(text: 'العائلات'),
                Tab(text: 'الشارات'),
                Tab(text: 'المزايا'),
                Tab(text: 'الإيديات'),
                Tab(text: 'التأثيرات'),
                Tab(text: 'الترفيه'),
                Tab(text: 'التوثيق'),
                Tab(text: 'الطلبات'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _buildFamiliesTab(),
              const AdminFamilyBadgesPage(),
              _buildPerksTab(),
              _buildHandIdsTab(),
              _buildHandEffectsTab(),
              _buildEntertainmentTab(),
              _buildVerificationTab(),
              const AdminFamilyRequestsPage(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFamiliesTab() {
    return Column(
      children: [
        _buildAddHeader(),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _db.collection('families').snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: Colors.amber));
              }

              final docs = snapshot.data?.docs ?? [];
              final filtered = docs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return (data['name'] ?? '')
                    .toString()
                    .toLowerCase()
                    .contains(_searchText.toLowerCase());
              }).toList();

              if (filtered.isEmpty) {
                return _buildEmptyState();
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final family = FamilyModel.fromFirestore(filtered[index]
                      as DocumentSnapshot<Map<String, dynamic>>);
                  return _buildFamilyCard(family);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPerksTab() {
    return const AdminFamilyStorePage(initialType: 'perk');
  }

  Widget _buildHandIdsTab() {
    return const AdminFamilyStorePage(initialType: 'hand_id');
  }

  Widget _buildHandEffectsTab() {
    return const AdminFamilyStorePage(initialType: 'hand_effect');
  }

  Widget _buildEntertainmentTab() {
    return const AdminFamilyStorePage(initialType: 'entertainment');
  }

  Widget _buildVerificationTab() {
    return SingleChildScrollView(
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_rounded,
                size: 80, color: accentGold.withValues(alpha: 0.1)),
            const SizedBox(height: 16),
            const Text('توثيق العائلات',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text('اختر عائلة لتوثيقها',
                style: TextStyle(color: Colors.white38, fontSize: 14)),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => _showVerificationDialog(),
              icon: const Icon(Icons.verified_user, color: Colors.black),
              label: const Text('توثيق عائلة',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                  backgroundColor: accentGold,
                  minimumSize: const Size(200, 50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Color(0xFF051211),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Column(
        children: [
          ElevatedButton.icon(
            onPressed: () => _showCreateFamilyDialog(),
            icon: const Icon(Icons.add_home_work_rounded, color: Colors.black),
            label: const Text('تأسيس عائلة ملكية جديدة',
                style: TextStyle(
                    color: Colors.black, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
                backgroundColor: accentGold,
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15))),
          ),
          const SizedBox(height: 15),
          TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'ابحث عن عائلة...',
              hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
              prefixIcon: Icon(Icons.search, color: accentGold, size: 20),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.05),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none),
            ),
            onChanged: (v) => setState(() => _searchText = v),
          ),
        ],
      ),
    );
  }

  void _showCreateFamilyDialog() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final sloganCtrl = TextEditingController();
    File? selectedLogo;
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
          title: Text('تأسيس عائلة جديدة',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final picker = ImagePicker();
                    final img =
                        await picker.pickImage(source: ImageSource.gallery);
                    if (img != null) {
                      setModalState(() => selectedLogo = File(img.path));
                    }
                  },
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: Colors.white10,
                    backgroundImage:
                        selectedLogo != null ? FileImage(selectedLogo!) : null,
                    child: selectedLogo == null
                        ? Icon(Icons.add_a_photo, color: accentGold)
                        : null,
                  ),
                ),
                const SizedBox(height: 20),
                _buildRoyalField(nameCtrl, 'اسم العائلة', Icons.castle),
                const SizedBox(height: 12),
                _buildRoyalField(
                    sloganCtrl, 'شعار العائلة القصير', Icons.format_quote),
                const SizedBox(height: 12),
                _buildRoyalField(descCtrl, 'وصف العائلة', Icons.description,
                    maxLines: 2),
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
                  if (nameCtrl.text.isEmpty || selectedLogo == null) return;
                  setModalState(() => isLoading = true);
                  try {
                    final familyId = _db.collection('families').doc().id;
                    final logoUrl = await StorageService.uploadFamilyLogo(
                        familyId, selectedLogo!);

                    await _db.collection('families').doc(familyId).set({
                      'name': nameCtrl.text.trim(),
                      'logoUrl': logoUrl,
                      'slogan': sloganCtrl.text.trim(),
                      'description': descCtrl.text.trim(),
                      'creatorId': FirebaseAuth.instance.currentUser?.uid ?? '',
                      'level': 1,
                      'memberCount': 1,
                      'totalExp': 0,
                      'totalPoints': 0,
                      'dailyExp': 0,
                      'dailyPoints': 0,
                      'weeklyExp': 0,
                      'weeklyPoints': 0,
                      'monthlyExp': 0,
                      'monthlyPoints': 0,
                      'isVerified': true,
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
                child: const Text('تأسيس الآن'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoyalField(
      TextEditingController ctrl, String hint, IconData icon,
      {int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
        prefixIcon: Icon(icon, color: accentGold, size: 18),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildFamilyCard(FamilyModel family) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: accentGold.withValues(alpha: 0.1)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(15),
        tileColor: Colors.transparent,
        leading: CircleAvatar(
          radius: 30,
          backgroundColor: Colors.black,
          backgroundImage:
              family.logoUrl.isNotEmpty ? NetworkImage(family.logoUrl) : null,
          child: family.logoUrl.isEmpty
              ? Icon(Icons.castle, color: accentGold)
              : null,
        ),
        title: Text(family.name,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold),
            overflow: TextOverflow.ellipsis),
        subtitle: Text(family.slogan,
            style: TextStyle(
                color: accentGold.withValues(alpha: 0.5), fontSize: 11),
            overflow: TextOverflow.ellipsis),
        trailing: IconButton(
          icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
          onPressed: () => _confirmDelete(family),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(FamilyModel family) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF2A0000),
        title: const Text('حذف العائلة',
            style: TextStyle(color: Colors.redAccent)),
        content: Text('هل أنت متأكد من حذف عائلة (${family.name}) نهائياً؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('حذف')),
        ],
      ),
    );
    if (confirm == true) {
      await _db.collection('families').doc(family.id).delete();
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.castle_rounded,
              size: 80, color: accentGold.withValues(alpha: 0.1)),
          const SizedBox(height: 16),
          const Text('لا توجد عائلات مسجلة حالياً',
              style: TextStyle(color: Colors.white24, fontSize: 16)),
          const SizedBox(height: 10),
          TextButton(
              onPressed: _seedDemoFamily,
              child: Text('توليد عائلة تجريبية ✨',
                  style: TextStyle(color: accentGold))),
        ],
      ),
    );
  }

  Future<void> _seedDemoFamily() async {
    await _db.collection('families').add({
      'name': 'عائلة رويال دور',
      'logoUrl': '',
      'slogan': 'الملوك لا ينحنون',
      'description': 'العائلة الرسمية لتطبيق رويال دور',
      'creatorId': FirebaseAuth.instance.currentUser?.uid ?? '',
      'level': 10,
      'memberCount': 50,
      'isVerified': true,
      'totalExp': 0,
      'totalPoints': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  void _showVerificationDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
            side: BorderSide(color: accentGold.withValues(alpha: 0.3))),
        title: Text('توثيق عائلة',
            style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: StreamBuilder<QuerySnapshot>(
            stream: _db.collection('families').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(
                    child: CircularProgressIndicator(color: Colors.amber));
              }

              final families = snapshot.data!.docs;

              if (families.isEmpty) {
                return const Center(
                    child: Text('لا توجد عائلات حالياً',
                        style: TextStyle(color: Colors.white38)));
              }

              return ListView.builder(
                itemCount: families.length,
                itemBuilder: (context, index) {
                  final family = FamilyModel.fromFirestore(families[index]
                      as DocumentSnapshot<Map<String, dynamic>>);
                  final isVerified = family.isVerified;

                  return ListTile(
                    tileColor: Colors.transparent,
                    leading: CircleAvatar(
                      radius: 25,
                      backgroundImage: family.logoUrl.isNotEmpty
                          ? NetworkImage(family.logoUrl)
                          : null,
                      child: family.logoUrl.isEmpty
                          ? Icon(Icons.castle, color: accentGold, size: 20)
                          : null,
                    ),
                    title: Text(family.name,
                        style: const TextStyle(color: Colors.white)),
                    subtitle: Text(isVerified ? 'موثقة ✅' : 'غير موثقة',
                        style: TextStyle(
                            color: isVerified ? Colors.green : Colors.white38)),
                    trailing: isVerified
                        ? IconButton(
                            icon:
                                const Icon(Icons.verified, color: Colors.green),
                            onPressed: () => _unverifyFamily(family.id),
                          )
                        : ElevatedButton(
                            onPressed: () => _verifyFamily(family.id),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: accentGold,
                                foregroundColor: Colors.black),
                            child: const Text('توثيق'),
                          ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white38))),
        ],
      ),
    );
  }

  Future<void> _verifyFamily(String familyId) async {
    await _db.collection('families').doc(familyId).update({
      'isVerified': true,
      'verifiedAt': FieldValue.serverTimestamp(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تم توثيق العائلة بنجاح ✅'),
            backgroundColor: Colors.green),
      );
    }
  }

  Future<void> _unverifyFamily(String familyId) async {
    await _db.collection('families').doc(familyId).update({
      'isVerified': false,
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تم إلغاء توثيق العائلة'),
            backgroundColor: Colors.orange),
      );
    }
  }
}
