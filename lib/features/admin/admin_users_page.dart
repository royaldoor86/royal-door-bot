import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../services/storage_service.dart';
import '../../../../services/account_linking_service.dart';
import '../../../../services/anti_fake_account_service.dart';
import '../../../../services/notifications_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key});

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  final TextEditingController searchController = TextEditingController();
  String _searchText = "";

  // متغيرات التصفية المتقدمة
  String? _filterStatus; // all, active, banned
  String? _filterRole; // all, admin, user, owner
  String? _filterDateRange; // all, today, week, month
  int? _minBalance;

  final Color primaryDark = const Color(0xFF0A1F1C);
  final Color accentGold = const Color(0xFFD4AF37);

  // التحقق من صلاحيات المستخدم
  Future<bool> _checkAdminPermissions() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return false;

    final email = currentUser.email?.toLowerCase() ?? '';
    final isRoyalEmail = email == 'royaldoor86@gmail.com' ||
        email == 'doorty86@gmail.com' ||
        email == 'amjidhadi96@gmail.com' ||
        email == 'shahadhadi.h@gmail.com';

    if (isRoyalEmail) return true;

    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser.uid)
        .get();

    if (!userDoc.exists) return false;

    final userData = userDoc.data() as Map<String, dynamic>;
    final role = userData['role'] ?? 'user';
    final isAdmin = userData['isAdmin'] ?? false;
    final isOwner = userData['isOwner'] ?? false;

    return isAdmin ||
        isOwner ||
        role == 'admin' ||
        role == 'owner' ||
        role == 'developer' ||
        role == 'manager';
  }

  Future<void> _deleteUserAndBan(String uid, String name, String? email) async {
    // التحقق من الصلاحيات
    final hasPermission = await _checkAdminPermissions();
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('ليس لديك صلاحية للقيام بهذه العملية'),
            backgroundColor: Colors.red));
      }
      return;
    }

    if (!mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.redAccent, width: 0.5)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 10),
            Text("حذف وحظر نهائي",
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
            "هل أنت متأكد من حذف $name؟\n\nسيتم مسح كافة البيانات وحظر البريد الإلكتروني (${email ?? 'غير متوفر'}) من التسجيل مجدداً نهائياً 🚫.",
            style: const TextStyle(color: Colors.white70, fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child:
                  const Text("إلغاء", style: TextStyle(color: Colors.white38))),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10))),
              child: const Text("حذف وحظر",
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold))),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      // تأكيد ثانوي للعمليات الخطرة
      final secondConfirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.redAccent, width: 1)),
          title: const Row(
            children: [
              Icon(Icons.dangerous, color: Colors.red, size: 32),
              SizedBox(width: 10),
              Text("تحذير نهائي",
                  style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("هذه العملية لا يمكن التراجع عنها!",
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text("هل أنت متأكد تماماً من حذف $name وحظره نهائياً؟",
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 8),
              const Text(
                  "سيتم مسح جميع البيانات وحظر البريد الإلكتروني من التسجيل مجدداً",
                  style: TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("إلغاء",
                    style: TextStyle(color: Colors.white38))),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                child: const Text("نعم، أنا متأكد",
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold))),
          ],
        ),
      );

      if (secondConfirm != true) return;

      try {
        // 1. حظر البريد الإلكتروني في القائمة السوداء
        if (email != null && email.isNotEmpty) {
          await FirebaseFirestore.instance
              .collection('banned_emails')
              .doc(email)
              .set({
            'uid': uid,
            'name': name,
            'bannedAt': FieldValue.serverTimestamp(),
            'reason': 'Deleted and banned by admin through Users Management',
          });
        }

        // 2. الحذف من Auth عبر Cloud Function (adminBanUser يعطل الحساب حالياً)
        try {
          await FirebaseFunctions.instance
              .httpsCallable('adminBanUser')
              .call({'uid': uid, 'reason': 'Permanent Deletion & Ban'}).timeout(
                  const Duration(seconds: 5));
        } catch (e) {
          debugPrint("Cloud function error: $e");
        }

        // 3. الحذف من Firestore
        await FirebaseFirestore.instance.collection('users').doc(uid).delete();

        // تسجيل العملية الإدارية
        await FirebaseFirestore.instance.collection('admin_logs').add({
          'type': 'permanent_deletion',
          'adminId': FirebaseAuth.instance.currentUser?.uid,
          'targetUserId': uid,
          'targetUserName': name,
          'targetEmail': email,
          'timestamp': FieldValue.serverTimestamp(),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("تم حذف المستخدم وحظر بريده بنجاح ✅"),
              backgroundColor: Colors.green));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text("خطأ أثناء التنفيذ: $e"),
              backgroundColor: Colors.red));
        }
      }
    }
  }

  void _showBalanceEditor(
      BuildContext context, String uid, Map<String, dynamic> userData) {
    final amountController = TextEditingController();
    final reasonController = TextEditingController();
    String selectedCurrency = 'stars'; // stars, points, rewardGems, rewardStars
    String operationType = 'increase'; // increase, decrease

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (context, dialogSetState) {
        num currentVal = 0;
        String label = "";
        if (selectedCurrency == 'stars') {
          currentVal = (userData['stars'] ?? userData['stars'] ?? 0);
          label = "نجوم";
        } else if (selectedCurrency == 'points') {
          currentVal = (userData['points'] ?? 0);
          label = "نقطة 🍎";
        } else if (selectedCurrency == 'rewardGems') {
          currentVal =
              userData['rewardGems'] ?? userData['harvest_wallet'] ?? 0;
          label = "نقاط مكافآت الولاء الملكية";
        } else if (selectedCurrency == 'rewardStars') {
          currentVal =
              userData['rewardStars'] ?? userData['harvest_stars_wallet'] ?? 0;
          label = "نجوم مكافآت الولاء الملكية";
        }

        return AlertDialog(
          backgroundColor: const Color(0xFF0F1B25),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: accentGold, width: 0.5)),
          title: Text('تعديل تفعيل النقاط: ${userData['name']}',
              style: TextStyle(
                  color: accentGold, fontSize: 15, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    _choiceChip('نجوم', 'stars', selectedCurrency,
                        (val) => dialogSetState(() => selectedCurrency = val)),
                    _choiceChip('نقاط', 'points', selectedCurrency,
                        (val) => dialogSetState(() => selectedCurrency = val)),
                    _choiceChip(
                        'نقاط مكافآت الولاء الملكية',
                        'rewardGems',
                        selectedCurrency,
                        (val) => dialogSetState(() => selectedCurrency = val)),
                    _choiceChip(
                        'نجوم مكافآت الولاء الملكية',
                        'rewardStars',
                        selectedCurrency,
                        (val) => dialogSetState(() => selectedCurrency = val)),
                  ],
                ),
                const Divider(color: Colors.white10, height: 25),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _opButton('شحن', 'increase', operationType, Colors.green,
                        () => dialogSetState(() => operationType = 'increase')),
                    const SizedBox(width: 15),
                    _opButton('خصم نقاط', 'decrease', operationType, Colors.red,
                        () => dialogSetState(() => operationType = 'decrease')),
                  ],
                ),
                const SizedBox(height: 20),
                Text('النقاط الحالية: ${currentVal.toStringAsFixed(0)} $label',
                    style:
                        const TextStyle(color: Colors.white54, fontSize: 12)),
                const SizedBox(height: 15),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'المبلغ',
                    labelStyle: const TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    prefixIcon: const Icon(Icons.stars_rounded,
                        color: Colors.amber, size: 20),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'السبب (اختياري)',
                    labelStyle: const TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء',
                    style: TextStyle(color: Colors.white24))),
            ElevatedButton(
              onPressed: () async {
                // التحقق من الصلاحيات
                final hasPermission = await _checkAdminPermissions();
                if (!hasPermission) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('ليس لديك صلاحية للقيام بهذه العملية'),
                      backgroundColor: Colors.red));
                  return;
                }

                final amt = double.tryParse(amountController.text) ?? 0;
                if (amt <= 0) return;
                final finalAmt = operationType == 'increase' ? amt : -amt;

                final updates = <String, dynamic>{
                  selectedCurrency: FieldValue.increment(finalAmt),
                  'lastAdminAdjustment': {
                    'amount': finalAmt,
                    'currency': selectedCurrency,
                    'reason': reasonController.text,
                    'timestamp': FieldValue.serverTimestamp(),
                  }
                };
                // مزامنة stars مع stars (لأن النظام يستخدم stars كعملة أساسية)
                if (selectedCurrency == 'stars') {
                  updates['stars'] = FieldValue.increment(finalAmt);
                }
                if (selectedCurrency == 'rewardGems') {
                  updates['rewardGems'] = FieldValue.increment(finalAmt);
                  updates['harvest_wallet'] = FieldValue.increment(finalAmt);
                  updates['harvestWallet'] = FieldValue.increment(finalAmt);
                }
                if (selectedCurrency == 'rewardStars') {
                  updates['rewardStars'] = FieldValue.increment(finalAmt);
                  updates['harvest_stars_wallet'] =
                      FieldValue.increment(finalAmt);
                  updates['starsHarvestWallet'] =
                      FieldValue.increment(finalAmt);
                }

                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .update(updates);

                // تسجيل العملية الإدارية
                await FirebaseFirestore.instance.collection('admin_logs').add({
                  'type': 'balance_adjustment',
                  'adminId': FirebaseAuth.instance.currentUser?.uid,
                  'targetUserId': uid,
                  'targetUserName': userData['name'] ?? 'مستخدم',
                  'amount': finalAmt,
                  'currency': selectedCurrency,
                  'operation': operationType,
                  'reason': reasonController.text,
                  'timestamp': FieldValue.serverTimestamp(),
                });

                const currencyLabels = {
                  'stars': 'نجوم',
                  'points': 'نقاط',
                  'rewardGems': 'نقاط مكافآت الولاء الملكية',
                  'rewardStars': 'نجوم مكافآت الولاء الملكية',
                };
                final currencyLabel =
                    currencyLabels[selectedCurrency] ?? selectedCurrency;
                final isCharge = operationType == 'increase';
                await NotificationsService.notifyRoyalGrant(
                  userId: uid,
                  title: isCharge
                      ? 'تم شحن رصيدك من الديوان الملكي 💰'
                      : 'تم تعديل رصيدك من الديوان الملكي 📋',
                  body: isCharge
                      ? 'قام الديوان الملكي بشحن $amt $currencyLabel إلى حسابك.'
                      : 'قام الديوان الملكي بخصم $amt $currencyLabel من حسابك.'
                          '${reasonController.text.trim().isNotEmpty ? ' السبب: ${reasonController.text.trim()}' : ''}',
                );

                if (ctx.mounted) Navigator.pop(ctx);
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                      content: Text('تم تحديث الرصيد بنجاح ✅'),
                      backgroundColor: Colors.green));
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor:
                      operationType == 'increase' ? Colors.green : Colors.red),
              child: Text(
                  operationType == 'increase' ? 'تأكيد التفعيل' : 'تأكيد الخصم',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      }),
    );
  }

  void _showNotificationDialog(String uid, String userName) {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF0F1B25),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: accentGold, width: 0.5)),
          title: Text('إرسال إشعار إلى $userName',
              style: TextStyle(
                  color: accentGold, fontSize: 15, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'عنوان الإشعار',
                    labelStyle: const TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    prefixIcon: Icon(Icons.title, color: accentGold, size: 20),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(
                  controller: bodyController,
                  style: const TextStyle(color: Colors.white),
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: 'محتوى الإشعار',
                    labelStyle: const TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    prefixIcon:
                        Icon(Icons.message, color: accentGold, size: 20),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء',
                    style: TextStyle(color: Colors.white24))),
            ElevatedButton(
              onPressed: () async {
                if (titleController.text.isEmpty ||
                    bodyController.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('يرجى إدخال عنوان ومحتوى الإشعار'),
                      backgroundColor: Colors.orange));
                  return;
                }

                try {
                  await NotificationsService.sendPushNotification({
                    'targetUid': uid,
                    'title': titleController.text.trim(),
                    'body': bodyController.text.trim(),
                    'type': 'admin',
                    'additionalData': {'targetUid': uid},
                  });

                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('تم إرسال الإشعار بنجاح ✅'),
                        backgroundColor: Colors.green));
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('خطأ في الإرسال: $e'),
                        backgroundColor: Colors.red));
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: accentGold,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10))),
              child: const Text('إرسال',
                  style: TextStyle(
                      color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddVoiceRoomDialog(
      String uid, String userName, String ownerShortId) async {
    await showDialog(
      context: context,
      builder: (_) => _AddVoiceRoomDialog(
        uid: uid,
        userName: userName,
        ownerShortId: ownerShortId,
        accentGold: accentGold,
      ),
    );
  }

  void _showProfileImageEditor(
      String uid, String userName, String? currentImage) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F1B25),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: accentGold, width: 0.5)),
        title: Text('إدارة صورة $userName',
            style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (currentImage != null)
              ClipOval(
                child: SmartNetworkImage(currentImage,
                    width: 100, height: 100, fit: BoxFit.cover),
              )
            else
              const CircleAvatar(
                radius: 50,
                backgroundColor: Colors.white24,
                child: Icon(Icons.person, size: 50, color: Colors.white38),
              ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _uploadProfileImage(uid, userName);
              },
              icon: const Icon(Icons.upload),
              label: const Text('رفع صورة جديدة'),
              style: ElevatedButton.styleFrom(backgroundColor: accentGold),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: const Color(0xFF0F1B25),
                    title: const Text('حذف الصورة',
                        style: TextStyle(color: Colors.red)),
                    content: const Text('هل أنت متأكد من حذف الصورة الشخصية؟'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red),
                          child: const Text('حذف')),
                    ],
                  ),
                );

                if (confirm == true) {
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(uid)
                      .update({'profilePic': null});
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('تم حذف الصورة بنجاح'),
                        backgroundColor: Colors.green));
                  }
                }
              },
              icon: const Icon(Icons.delete),
              label: const Text('حذف الصورة'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            ),
          ],
        ),
      ),
    );
  }

  void _showFamilyManagementDialog(
      String uid, String userName, String? familyId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F1B25),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: accentGold, width: 0.5)),
        title: Text('إدارة عائلة $userName',
            style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (familyId != null)
              Column(
                children: [
                  const Text('الانتماء الحالي:',
                      style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 8),
                  Text(familyId,
                      style: TextStyle(color: accentGold, fontSize: 16)),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: const Color(0xFF0F1B25),
                          title: const Text('طرد من العائلة',
                              style: TextStyle(color: Colors.red)),
                          content: const Text(
                              'هل أنت متأكد من طرد هذا المستخدم من العائلة؟'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('إلغاء')),
                            ElevatedButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red),
                                child: const Text('طرد')),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(uid)
                            .update({'familyId': null, 'familyRole': null});
                        await NotificationsService.notifyRoyalGrant(
                          userId: uid,
                          title: 'إجراء إداري من الديوان الملكي 🏰',
                          body:
                              'تم طردك من العائلة من قبل إدارة الديوان الملكي.',
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('تم طرد المستخدم من العائلة'),
                                  backgroundColor: Colors.green));
                        }
                      }
                    },
                    icon: const Icon(Icons.exit_to_app),
                    label: const Text('طرد من العائلة'),
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  ),
                ],
              )
            else
              Column(
                children: [
                  const Text('المستخدم غير منتمي لعائلة',
                      style: TextStyle(color: Colors.white38)),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showCreateFamilyForUserDialog(uid, userName);
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة لعائلة'),
                    style:
                        ElevatedButton.styleFrom(backgroundColor: accentGold),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  void _showCreateFamilyForUserDialog(String userId, String userName) {
    final nameController = TextEditingController();
    final sloganController = TextEditingController();
    final descriptionController = TextEditingController();
    File? selectedLogo;
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF0F1B25),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: accentGold, width: 0.5)),
          title: Text('إنشاء عائلة لـ $userName',
              style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final image = await ImagePicker()
                        .pickImage(source: ImageSource.gallery);
                    if (image != null) {
                      setDialogState(() => selectedLogo = File(image.path));
                    }
                  },
                  child: CircleAvatar(
                    radius: 34,
                    backgroundColor: Colors.white10,
                    backgroundImage:
                        selectedLogo != null ? FileImage(selectedLogo!) : null,
                    child: selectedLogo == null
                        ? Icon(Icons.add_a_photo, color: accentGold)
                        : null,
                  ),
                ),
                const SizedBox(height: 16),
                _adminFamilyField(nameController, 'اسم العائلة', Icons.castle),
                const SizedBox(height: 10),
                _adminFamilyField(
                    sloganController, 'شعار العائلة', Icons.format_quote),
                const SizedBox(height: 10),
                _adminFamilyField(
                    descriptionController, 'وصف العائلة', Icons.description,
                    maxLines: 3),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed:
                    isLoading ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      if (nameController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('أدخل اسم العائلة أولاً')));
                        return;
                      }
                      setDialogState(() => isLoading = true);
                      try {
                        final hasPermission = await _checkAdminPermissions();
                        if (!hasPermission) {
                          throw 'ليس لديك صلاحية لإنشاء عائلة';
                        }

                        final familyRef = FirebaseFirestore.instance
                            .collection('families')
                            .doc();
                        final logoUrl = selectedLogo == null
                            ? ''
                            : await StorageService.uploadFamilyLogo(
                                familyRef.id, selectedLogo!);
                        final userRef = FirebaseFirestore.instance
                            .collection('users')
                            .doc(userId);

                        await FirebaseFirestore.instance
                            .runTransaction((transaction) async {
                          final userSnapshot = await transaction.get(userRef);
                          if (!userSnapshot.exists) throw 'المستخدم غير موجود';
                          if (userSnapshot.data()?['familyId'] != null) {
                            throw 'المستخدم منضم لعائلة بالفعل';
                          }

                          transaction.set(familyRef, {
                            'name': nameController.text.trim(),
                            'logoUrl': logoUrl,
                            'slogan': sloganController.text.trim(),
                            'description': descriptionController.text.trim(),
                            'creatorId': userId,
                            'level': 1,
                            'maxMembers': 50,
                            'memberCount': 1,
                            'totalExp': 0,
                            'totalPoints': 0,
                            'dailyExp': 0,
                            'dailyPoints': 0,
                            'weeklyExp': 0,
                            'weeklyPoints': 0,
                            'monthlyExp': 0,
                            'monthlyPoints': 0,
                            'minLevelToJoin': 1,
                            'familyGems': 0,
                            'familyCoins': 0,
                            'perks': {},
                            'isPrivate': false,
                            'isVerified': true,
                            'createdAt': FieldValue.serverTimestamp(),
                          });
                          transaction.update(userRef, {
                            'familyId': familyRef.id,
                            'familyRole': 'leader',
                          });
                          transaction.set(
                              familyRef.collection('members').doc(userId), {
                            'uid': userId,
                            'role': 'leader',
                            'joinedAt': FieldValue.serverTimestamp(),
                            'totalContribution': 0,
                            'lastClaimedLevel': 1,
                          });
                        });

                        await NotificationsService.notifyRoyalGrant(
                          userId: userId,
                          title: 'عائلة ملكية جديدة لك 🏰',
                          body:
                              'قام الديوان الملكي بإنشاء عائلة "${nameController.text.trim()}" وربطك بها كقائد.',
                        );

                        if (!mounted) return;
                        Navigator.pop(dialogContext);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content:
                                Text('تم إنشاء العائلة وربطها بـ $userName'),
                            backgroundColor: Colors.green));
                      } catch (error) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('تعذر إنشاء العائلة: $error'),
                              backgroundColor: Colors.red));
                        }
                      } finally {
                        if (mounted) setDialogState(() => isLoading = false);
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: accentGold),
              child: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('إنشاء وربط'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _adminFamilyField(
      TextEditingController controller, String hint, IconData icon,
      {int maxLines = 1}) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
        prefixIcon: Icon(icon, color: accentGold, size: 18),
        filled: true,
        fillColor: Colors.white10,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none),
      ),
    );
  }

  Widget _choiceChip(
      String label, String value, String current, Function(String) onSelect) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 10)),
      selected: current == value,
      onSelected: (s) => onSelect(value),
      selectedColor: accentGold.withValues(alpha: 0.3),
      labelStyle:
          TextStyle(color: current == value ? accentGold : Colors.white54),
    );
  }

  Widget _opButton(String label, String type, String current, Color color,
      VoidCallback onTap) {
    bool isSel = current == type;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSel ? color.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSel ? color : Colors.white12),
        ),
        child: Text(label,
            style: TextStyle(
                color: isSel ? color : Colors.white38,
                fontWeight: FontWeight.bold)),
      ),
    );
  }

  Future<void> _banUser(String uid, String name, bool isBanned) async {
    final action = isBanned ? 'فك الحظر' : 'حظر الحساب';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF101B2B),
        title: Text(action, style: const TextStyle(color: Colors.white)),
        content: Text(
          isBanned
              ? 'سيتم السماح للحساب بتسجيل الدخول من جديد.'
              : 'سيتم تعطيل الحساب وحظر البريد والهاتف ومعرّف Facebook المرتبط به.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
                backgroundColor: isBanned ? Colors.green : Colors.orange),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        isBanned ? 'adminUnbanUser' : 'adminBanUser',
      );
      await callable.call({
        'uid': uid,
        if (!isBanned) 'reason': 'حظر من لوحة الديوان الملكي',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              isBanned ? 'تم فك حظر $name' : 'تم حظر $name ومعرّفات تسجيله'),
          backgroundColor: isBanned ? Colors.green : Colors.orange,
        ));
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر تنفيذ $action: ${error.message ?? error.code}'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  Future<void> _deleteUser(String uid, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF101B2B),
        title: const Text('حذف الحساب بالكامل',
            style: TextStyle(color: Colors.redAccent)),
        content: Text(
          'سيتم حذف $name من Firebase Authentication وجميع بياناته المرتبطة. لا يمكن التراجع عن العملية.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await FirebaseFunctions.instance
          .httpsCallable('adminDeleteUser')
          .call({'uid': uid});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم حذف الحساب وجميع بياناته'),
            backgroundColor: Colors.green));
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر حذف الحساب: ${error.message ?? error.code}'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  Future<void> _showUserActions(String uid, Map<String, dynamic> data) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final bool isBanned = data['isBanned'] ?? data['banned'] ?? false;
        final bool isAdminUser =
            data['role'] == 'admin' || data['role'] == 'owner';

        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          builder: (_, controller) => Container(
            decoration: const BoxDecoration(
              color: Color(0xFF161B22),
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                    child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                            color: Colors.white12,
                            borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 25,
                      backgroundImage: (data['profilePic'] ?? '').isNotEmpty
                          ? NetworkImage(data['profilePic'])
                          : null,
                      child: (data['profilePic'] ?? '').isEmpty
                          ? const Icon(Icons.person)
                          : null,
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(data['name'] ?? 'مستخدم',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18)),
                          Text(
                              "ID: ${data['royalId']} | ${_getAuthProviderDisplay(data)}",
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 11)),
                          const SizedBox(height: 4),
                          Text(_getAuthProviderDetails(data),
                              style: const TextStyle(
                                  color: Colors.white24, fontSize: 10)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 25),
                _buildActionGroup("عرض المعلومات", [
                  _actionItem(
                      Icons.contact_page, "معلومات الاتصال", Colors.blueAccent,
                      () {
                    Navigator.pop(ctx);
                    _showUserContactInfo(uid, data);
                  }),
                  _actionItem(Icons.notifications_active, "إرسال إشعار",
                      Colors.purpleAccent, () {
                    Navigator.pop(ctx);
                    _showNotificationDialog(uid, data['name'] ?? 'مستخدم');
                  }),
                  _actionItem(Icons.mic, "إضافة غرفة صوتية عادية", Colors.amber,
                      () {
                    Navigator.pop(ctx, 'add_voice_room');
                  }),
                  _actionItem(Icons.camera_alt, "إدارة الصورة الشخصية",
                      Colors.orangeAccent, () {
                    Navigator.pop(ctx);
                    _showProfileImageEditor(
                        uid, data['name'] ?? 'مستخدم', data['profilePic']);
                  }),
                  _actionItem(
                      Icons.family_restroom, "إدارة العائلة", Colors.tealAccent,
                      () {
                    Navigator.pop(ctx);
                    _showFamilyManagementDialog(
                        uid, data['name'] ?? 'مستخدم', data['familyId']);
                  }),
                ]),
                const SizedBox(height: 25),
                _buildActionGroup("الإدارة المالية", [
                  _actionItem(Icons.account_balance_wallet,
                      "تعديل تفعيل النقاط", Colors.greenAccent, () {
                    Navigator.pop(ctx);
                    _showBalanceEditor(context, uid, data);
                  }),
                ]),
                _buildActionGroup("الحماية والتحكم", [
                  _actionItem(
                      isBanned ? Icons.lock_open : Icons.lock,
                      isBanned ? "فك الحظر" : "حظر الحساب",
                      isBanned ? Colors.green : Colors.orangeAccent, () {
                    Navigator.pop(ctx);
                    _banUser(uid, data['name'] ?? 'مستخدم', isBanned);
                  }),
                  _actionItem(Icons.gavel, "تعيين كمستخدم عادي", Colors.grey,
                      () async {
                    // التحقق من الصلاحيات
                    final hasPermission = await _checkAdminPermissions();
                    if (!hasPermission) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('ليس لديك صلاحية للقيام بهذه العملية'),
                                backgroundColor: Colors.red));
                      }
                      return;
                    }

                    await FirebaseFirestore.instance
                        .collection('users')
                        .doc(uid)
                        .update({'role': 'user'});

                    // تسجيل العملية الإدارية
                    await FirebaseFirestore.instance
                        .collection('admin_logs')
                        .add({
                      'type': 'role_change',
                      'adminId': FirebaseAuth.instance.currentUser?.uid,
                      'targetUserId': uid,
                      'targetUserName': data['name'] ?? 'مستخدم',
                      'oldRole': data['role'],
                      'newRole': 'user',
                      'timestamp': FieldValue.serverTimestamp(),
                    });

                    await NotificationsService.notifyRoyalGrant(
                      userId: uid,
                      title: 'تحديث الرتبة من الديوان الملكي 📋',
                      body:
                          'تم تغيير رتبتك في الديوان الملكي إلى "مستخدم عادي".',
                    );

                    if (ctx.mounted) Navigator.pop(ctx);
                  }, show: isAdminUser),
                  _actionItem(
                      Icons.admin_panel_settings, "ترقية لمسؤول", Colors.amber,
                      () async {
                    // التحقق من الصلاحيات
                    final hasPermission = await _checkAdminPermissions();
                    if (!hasPermission) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content:
                                    Text('ليس لديك صلاحية للقيام بهذه العملية'),
                                backgroundColor: Colors.red));
                      }
                      return;
                    }

                    await FirebaseFirestore.instance
                        .collection('users')
                        .doc(uid)
                        .update({'role': 'admin'});

                    // تسجيل العملية الإدارية
                    await FirebaseFirestore.instance
                        .collection('admin_logs')
                        .add({
                      'type': 'role_change',
                      'adminId': FirebaseAuth.instance.currentUser?.uid,
                      'targetUserId': uid,
                      'targetUserName': data['name'] ?? 'مستخدم',
                      'oldRole': data['role'],
                      'newRole': 'admin',
                      'timestamp': FieldValue.serverTimestamp(),
                    });

                    await NotificationsService.notifyRoyalGrant(
                      userId: uid,
                      title: 'ترقية ملكية جديدة 👑',
                      body:
                          'قام الديوان الملكي بترقيتك إلى "مسؤول". تهانينا!',
                    );

                    if (ctx.mounted) Navigator.pop(ctx);
                  }, show: !isAdminUser),
                ]),
                _buildActionGroup("منطقة الخطر", [
                  _actionItem(Icons.delete_forever, "حذف الحساب بالكامل",
                      Colors.redAccent, () {
                    Navigator.pop(ctx);
                    _deleteUser(uid, data['name'] ?? 'مستخدم');
                  }),
                  _actionItem(Icons.gavel, "حذف وحظر نهائي للبريد",
                      Colors.red, () {
                    Navigator.pop(ctx);
                    _deleteUserAndBan(uid, data['name'] ?? 'مستخدم',
                        data['email']?.toString());
                  }),
                ]),
                const SizedBox(height: 30),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action != 'add_voice_room') return;
    await _showAddVoiceRoomDialog(
      uid,
      data['name'] ?? 'مستخدم',
      (data['shortId'] ?? data['royalId'] ?? uid).toString(),
    );
  }

  Widget _buildActionGroup(String title, List<Widget> children) {
    List<Widget> visible = children.where((c) {
      if (c is _ActionItemWrapper) return c.show;
      return true;
    }).toList();

    if (visible.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 10, bottom: 8, top: 15),
          child: Text(title,
              style: TextStyle(
                  color: accentGold,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1)),
        ),
        Container(
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(15)),
          child: Column(children: visible),
        ),
      ],
    );
  }

  Widget _actionItem(
      IconData icon, String title, Color color, VoidCallback onTap,
      {bool show = true}) {
    return _ActionItemWrapper(
      show: show,
      child: Material(
        color: const Color(0xFF161B22),
        child: ListTile(
          leading: Icon(icon, color: color, size: 22),
          title: Text(title,
              style: const TextStyle(color: Colors.white, fontSize: 14)),
          trailing: const Icon(Icons.arrow_forward_ios,
              color: Colors.white10, size: 12),
          onTap: onTap,
        ),
      ),
    );
  }

  Future<void> _uploadProfileImage(String uid, String userName) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);

    if (image == null) return;

    try {
      final file = kIsWeb ? image : File(image.path);
      final imageUrl = await StorageService.uploadProfileImage(uid, file);

      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'profilePic': imageUrl});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم رفع الصورة بنجاح ✅'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ في رفع الصورة: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _showAdminsDialog() async {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF101B2B),
        title: Row(
          children: [
            Icon(Icons.admin_panel_settings, color: accentGold),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('المسؤولين',
                  style: TextStyle(color: Colors.white, fontSize: 18)),
            ),
            IconButton(
              tooltip: 'إضافة مسؤول',
              icon: Icon(Icons.person_add_alt_1, color: accentGold),
              onPressed: () {
                Navigator.pop(dialogContext);
                _showAddAdminDialog();
              },
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: StableStreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .limit(500)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 120,
                  child: Center(
                      child: CircularProgressIndicator(color: Colors.amber)),
                );
              }

              final admins = (snapshot.data?.docs ?? []).where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return data['role'] == 'admin' ||
                    data['role'] == 'owner' ||
                    data['isAdmin'] == true;
              }).toList();

              if (admins.isEmpty) {
                return const SizedBox(
                  height: 100,
                  child: Center(
                    child: Text('لا يوجد مسؤولون حاليًا',
                        style: TextStyle(color: Colors.white54)),
                  ),
                );
              }

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1.5,
                ),
                itemCount: admins.length,
                itemBuilder: (context, index) {
                  final doc = admins[index];
                  final data = doc.data() as Map<String, dynamic>;
                  final isOwner =
                      data['role'] == 'owner' || data['isOwner'] == true;
                  return Material(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: isOwner
                          ? null
                          : () {
                              Navigator.pop(dialogContext);
                              _removeAdmin(doc.id,
                                  data['name']?.toString() ?? 'المسؤول');
                            },
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor:
                                  accentGold.withValues(alpha: 0.14),
                              backgroundImage:
                                  (data['profilePic'] ?? '')
                                          .toString()
                                          .isNotEmpty
                                      ? NetworkImage(
                                          data['profilePic'].toString())
                                      : null,
                              child:
                                  (data['profilePic'] ?? '')
                                          .toString()
                                          .isEmpty
                                      ? Icon(Icons.person,
                                          color: accentGold, size: 18)
                                      : null,
                            ),
                            const SizedBox(height: 6),
                            Text(data['name']?.toString() ?? 'مسؤول',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 11)),
                            Text(
                              '${data['email'] ?? 'بدون بريد'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 9),
                            ),
                            const Spacer(),
                            isOwner
                                ? const Icon(Icons.verified,
                                    color: Colors.amber, size: 18)
                                : const Icon(Icons.person_remove,
                                    color: Colors.redAccent, size: 18),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق', style: TextStyle(color: Colors.white54)),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddAdminDialog() async {
    final controller = TextEditingController();
    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF101B2B),
        title: const Text('إضافة مسؤول', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'UID أو البريد الإلكتروني',
            labelStyle: const TextStyle(color: Colors.white54),
            prefixIcon: Icon(Icons.badge_outlined, color: accentGold),
            enabledBorder: OutlineInputBorder(
                borderSide:
                    BorderSide(color: accentGold.withValues(alpha: 0.35))),
            focusedBorder:
                OutlineInputBorder(borderSide: BorderSide(color: accentGold)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white54))),
          FilledButton(
            onPressed: () async {
              final success = await _addAdminByUidOrEmail(controller.text);
              if (dialogContext.mounted) Navigator.pop(dialogContext, success);
            },
            style: FilledButton.styleFrom(backgroundColor: accentGold),
            child: const Text('إضافة', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تمت إضافة المسؤول بنجاح'),
          backgroundColor: Colors.green));
      _showAdminsDialog();
    }
  }

  Future<bool> _addAdminByUidOrEmail(String value) async {
    final identifier = value.trim();
    if (identifier.isEmpty) return false;

    try {
      final hasPermission = await _checkAdminPermissions();
      if (!hasPermission) return false;

      DocumentSnapshot<Map<String, dynamic>>? userDoc;
      if (identifier.contains('@')) {
        final result = await FirebaseFirestore.instance
            .collection('users')
            .where('email', isEqualTo: identifier.toLowerCase())
            .limit(1)
            .get();
        if (result.docs.isNotEmpty) userDoc = result.docs.first;
      } else {
        userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(identifier)
            .get();
      }

      if (userDoc == null || !userDoc.exists) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('لم يتم العثور على مستخدم بهذا UID أو البريد'),
              backgroundColor: Colors.red));
        }
        return false;
      }

      await userDoc.reference.update({'role': 'admin', 'isAdmin': true});
      await FirebaseFirestore.instance.collection('admin_logs').add({
        'type': 'role_change',
        'adminId': FirebaseAuth.instance.currentUser?.uid,
        'targetUserId': userDoc.id,
        'newRole': 'admin',
        'timestamp': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر إضافة المسؤول: $e'),
            backgroundColor: Colors.red));
      }
      return false;
    }
  }

  Future<void> _removeAdmin(String uid, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF101B2B),
        title: const Text('حذف المسؤول', style: TextStyle(color: Colors.white)),
        content: Text('هل تريد إزالة صلاحيات المسؤول من $name؟',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white54))),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              child: const Text('حذف المسؤول')),
        ],
      ),
    );
    if (confirmed != true) return;

    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      'role': 'user',
      'isAdmin': false,
    });
    await FirebaseFirestore.instance.collection('admin_logs').add({
      'type': 'role_change',
      'adminId': FirebaseAuth.instance.currentUser?.uid,
      'targetUserId': uid,
      'newRole': 'user',
      'timestamp': FieldValue.serverTimestamp(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تم حذف المسؤول'), backgroundColor: Colors.green));
      _showAdminsDialog();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: primaryDark,
      appBar: AppBar(
        title: const Text('إدارة رعية رويال دور',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: searchController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'ابحث (ID / اسم / بريد)...',
                hintStyle: const TextStyle(color: Colors.white24),
                prefixIcon: Icon(Icons.search, color: accentGold),
                suffixIcon: IconButton(
                  icon: Icon(Icons.filter_list, color: accentGold),
                  onPressed: _showFilterDialog,
                ),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none),
              ),
              onChanged: (v) => setState(() => _searchText = v.toLowerCase()),
            ),
          ),
          if (_filterStatus != null ||
              _filterRole != null ||
              _filterDateRange != null ||
              _minBalance != null)
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Wrap(
                spacing: 8,
                children: [
                  if (_filterStatus != null)
                    _filterChip(
                        'الحالة: ${_getFilterStatusLabel(_filterStatus!)}',
                        () => setState(() => _filterStatus = null)),
                  if (_filterRole != null)
                    _filterChip('الرتبة: ${_getFilterRoleLabel(_filterRole!)}',
                        () => setState(() => _filterRole = null)),
                  if (_filterDateRange != null)
                    _filterChip(
                        'التاريخ: ${_getFilterDateLabel(_filterDateRange!)}',
                        () => setState(() => _filterDateRange = null)),
                  if (_minBalance != null)
                    _filterChip('الحد الأدنى: $_minBalance',
                        () => setState(() => _minBalance = null)),
                ],
              ),
            ),
          // قسم الإحصائيات
          StableStreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .limit(1000)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              final users = snapshot.data!.docs;
              int totalUsers = users.length;
              int bannedUsers = users
                  .where((u) =>
                      (u.data() as Map<String, dynamic>)['isBanned'] == true)
                  .length;
              int adminUsers = users
                  .where((u) =>
                      (u.data() as Map<String, dynamic>)['role'] == 'admin' ||
                      (u.data() as Map<String, dynamic>)['role'] == 'owner' ||
                      (u.data() as Map<String, dynamic>)['isAdmin'] == true)
                  .length;
              int totalCoins = users.fold<int>(
                  0,
                  (total, u) =>
                      total +
                      (((u.data() as Map<String, dynamic>)['stars'] ?? 0)
                              as num)
                          .toInt());
              int totalGems = users.fold<int>(
                  0,
                  (total, u) =>
                      total +
                      (((u.data() as Map<String, dynamic>)['points'] ?? 0)
                              as num)
                          .toInt());

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(15),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.05)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.analytics, color: accentGold, size: 20),
                        const SizedBox(width: 8),
                        const Text('إحصائيات النظام',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14)),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.file_download,
                              color: Colors.blueAccent, size: 18),
                          onPressed: () => _exportUsersData(users),
                          tooltip: 'تصدير البيانات',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _statItem('المستخدمين', totalUsers.toString(),
                              Icons.people, Colors.blue),
                          const SizedBox(width: 20),
                          _statItem('المحظورين', bannedUsers.toString(),
                              Icons.block, Colors.red),
                          const SizedBox(width: 20),
                          InkWell(
                            onTap: _showAdminsDialog,
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              child: _statItem(
                                  'المسؤولين',
                                  adminUsers.toString(),
                                  Icons.admin_panel_settings,
                                  Colors.amber),
                            ),
                          ),
                          const SizedBox(width: 20),
                          _statItem('إجمالي النجوم', _formatNumber(totalCoins),
                              Icons.stars_rounded, Colors.green),
                          const SizedBox(width: 20),
                          _statItem('إجمالي النقاط', _formatNumber(totalGems),
                              Icons.circle, Colors.blueAccent),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: StableStreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .limit(500) // إزالة orderBy لعرض جميع المستخدمين حتى بدون createdAt
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return Center(
                      child: CircularProgressIndicator(color: accentGold));
                }
                var docs = snapshot.data!.docs;

                // ترتيب حسب createdAt إن وجد، ثم حسب المعرف
                docs.sort((a, b) {
                  final aData = a.data() as Map<String, dynamic>;
                  final bData = b.data() as Map<String, dynamic>;
                  final aCreatedAt = aData['createdAt'] as Timestamp?;
                  final bCreatedAt = bData['createdAt'] as Timestamp?;

                  if (aCreatedAt != null && bCreatedAt != null) {
                    return bCreatedAt.compareTo(aCreatedAt); // descending
                  } else if (aCreatedAt != null) {
                    return -1;
                  } else if (bCreatedAt != null) {
                    return 1;
                  } else {
                    return b.id.compareTo(a.id); // ترتيب حسب ID
                  }
                });

                if (_searchText.isNotEmpty) {
                  docs = docs.where((doc) {
                    final data = doc.data() as Map<String, dynamic>;
                    return (data['name'] ?? '')
                            .toString()
                            .toLowerCase()
                            .contains(_searchText) ||
                        (data['royalId'] ?? '')
                            .toString()
                            .toLowerCase()
                            .contains(_searchText) ||
                        (data['email'] ?? '')
                            .toString()
                            .toLowerCase()
                            .contains(_searchText) ||
                        doc.id.toLowerCase().contains(_searchText);
                  }).toList();
                }
                // تطبيق الفلاتر المتقدمة
                docs = docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return _applyFilters(data);
                }).toList();
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 0.9, spacing: 10),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final uid = docs[index].id;

                    return Container(
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.05))),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _showUserActions(uid, data),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                        radius: 18,
                                        backgroundImage:
                                            (data['profilePic'] ?? '')
                                                    .isNotEmpty
                                                ? NetworkImage(
                                                    data['profilePic'])
                                                : null,
                                        child:
                                            (data['profilePic'] ?? '')
                                                    .isEmpty
                                                ? Icon(Icons.person,
                                                    color: accentGold,
                                                    size: 18)
                                                : null),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                          data['name'] ?? 'مستخدم',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12)),
                                    ),
                                    const Icon(Icons.more_vert,
                                        color: Colors.white24, size: 16),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _buildAuthProviderIcon(data),
                                    Text(_getAuthProviderDisplay(data),
                                        style: const TextStyle(
                                            color: Colors.white38,
                                            fontSize: 9)),
                                    Text("ID: ${data['royalId']}",
                                        style: const TextStyle(
                                            color: Colors.white38,
                                            fontSize: 9)),
                                  ],
                                ),
                                if (data['email'] != null &&
                                    data['email']
                                        .toString()
                                        .isNotEmpty)
                                  Text(data['email'],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white30,
                                          fontSize: 8)),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _miniStat(
                                        Icons.stars,
                                        "${data['stars'] ?? data['stars'] ?? 0}",
                                        Colors.amber),
                                    _miniStat(Icons.circle,
                                        "${data['points'] ?? 0}",
                                        Colors.blue),
                                    _miniStat(
                                        Icons.account_balance_wallet,
                                        "${data['harvest_wallet'] ?? 0}",
                                        Colors.green),
                                    _miniStat(
                                        (data['isActive'] ?? true) == true
                                            ? Icons.check_circle
                                            : Icons.cancel,
                                        (data['isActive'] ?? true) == true
                                            ? 'نشط'
                                            : 'معطل',
                                        (data['isActive'] ?? true) == true
                                            ? Colors.green
                                            : Colors.red),
                                    GestureDetector(
                                      onTap: () =>
                                          _showUserContactInfo(uid, data),
                                      child: Container(
                                        padding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 3),
                                        decoration: BoxDecoration(
                                          color: accentGold.withValues(
                                              alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: accentGold.withValues(
                                                alpha: 0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.contact_page,
                                                color: accentGold,
                                                size: 11),
                                            const SizedBox(width: 3),
                                            Text(
                                              'اتصال',
                                              style: TextStyle(
                                                color: accentGold,
                                                fontSize: 8,
                                                fontWeight:
                                                    FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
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

  Widget _miniStat(IconData icon, String val, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 10),
          const SizedBox(width: 4),
          Text(val,
              style: TextStyle(
                  color: color,
                  fontSize: 9,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildAuthProviderIcon(Map<String, dynamic> data) {
    final provider = data['authProvider'] ?? 'email';
    IconData icon;
    Color color;

    switch (provider) {
      case 'google':
        icon = Icons.g_mobiledata;
        color = Colors.red;
        break;
      case 'facebook':
        icon = Icons.facebook;
        color = Colors.blue;
        break;
      case 'phone':
        icon = Icons.phone;
        color = Colors.green;
        break;
      default:
        icon = Icons.email;
        color = Colors.orange;
        break;
    }

    return Icon(icon, color: color, size: 14);
  }

  String _getAuthProviderDisplay(Map<String, dynamic> data) {
    final provider = data['authProvider'] ?? 'email';
    switch (provider) {
      case 'google':
        return 'جوجل';
      case 'facebook':
        return 'فيسبوك';
      case 'phone':
        return 'رقم هاتف';
      default:
        return 'إيميل';
    }
  }

  String _getAuthProviderDetails(Map<String, dynamic> data) {
    final provider = data['authProvider'] ?? 'email';
    final rawDetails = data['authProviderDetails'];
    final details =
        rawDetails is Map ? Map<String, dynamic>.from(rawDetails) : null;

    final email = data['email'] ?? details?['email'];
    final phoneNumber = data['phoneNumber'] ?? details?['phoneNumber'];

    switch (provider) {
      case 'google':
        return email ?? details?['displayName'] ?? 'حساب جوجل';
      case 'facebook':
        return email ?? details?['name'] ?? 'حساب فيسبوك';
      case 'phone':
        return phoneNumber ?? 'رقم هاتف';
      default:
        return email ?? 'بدون إيميل';
    }
  }

  /// عرض معلومات الاتصال الكاملة للمستخدم
  Future<void> _showUserContactInfo(
      String uid, Map<String, dynamic> userData) async {
    try {
      final contactInfo = await AccountLinkingService.getAllContactInfo(uid);

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF0F1B25),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: accentGold, width: 0.5)),
          title: Row(
            children: [
              Icon(Icons.contact_page, color: accentGold, size: 24),
              const SizedBox(width: 10),
              Text('معلومات الاتصال',
                  style: TextStyle(
                      color: accentGold, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // معلومات الحساب الأساسي
                _buildContactSection('الحساب الأساسي', [
                  _buildContactItem('UID', contactInfo['primaryUid'] ?? uid),
                  _buildContactItem(
                    'المعرف الملكي (ID)',
                    userData['royalId'] ?? userData['shortId'] ?? 'غير متوفر'),
                  _buildContactItem(
                    'الاسم', contactInfo['name'] ?? userData['name'] ?? 'غير متوفر'),
                  _buildContactItem(
                    'البريد الإلكتروني',
                    contactInfo['email'] ?? userData['email'] ?? 'غير متوفر'),
                  _buildContactItem(
                    'رقم الهاتف',
                    contactInfo['phoneNumber'] ??
                      userData['phoneNumber'] ??
                      'غير متوفر'),
                  _buildContactItem(
                    'حالة الحساب',
                    (userData['isActive'] ?? true) == true ? 'نشط ✅' : 'غير نشط ❌',
                    isStatus: true,
                  ),
                  _buildContactAction(
                    'تغيير حالة الحساب',
                    (userData['isActive'] ?? true) == true ? 'تعطيل الحساب' : 'تفعيل الحساب',
                    (userData['isActive'] ?? true) == true ? Icons.block : Icons.check_circle,
                    (userData['isActive'] ?? true) == true ? Colors.red : Colors.green,
                    () => _toggleUserActivation(uid, userData),
                  ),
                ]),

                const Divider(color: Colors.white10, height: 20),

                // معلومات الحسابات المرتبطة
                if (contactInfo['linkedProviders'] != null) ...[
                  ..._buildLinkedProvidersSection(
                      contactInfo['linkedProviders'] is Map
                          ? Map<String, dynamic>.from(
                              contactInfo['linkedProviders'] as Map)
                          : <String, dynamic>{}),
                ],

                // معلومات مقدمي الخدمة
                _buildContactSection('طرق تسجيل الدخول', [
                  if (userData['email'] != null &&
                      userData['email'].toString().isNotEmpty)
                    _buildContactItem('البريد الإلكتروني', userData['email']),
                  if (userData['phoneNumber'] != null &&
                      userData['phoneNumber'].toString().isNotEmpty)
                    _buildContactItem('رقم الهاتف', userData['phoneNumber']),
                  if (userData['authProvider'] != null)
                    _buildContactItem(
                        'المزود الحالي', _getAuthProviderDisplay(userData)),
                  if (userData['authProviders'] != null &&
                      userData['authProviders'].toString().isNotEmpty)
                    _buildContactItem('جميع المزودين',
                        (userData['authProviders'] as List).join(', ')),
                  if (userData['lastAuthProvider'] != null)
                    _buildContactItem(
                        'آخر تسجيل دخول', userData['lastAuthProvider']),
                  if (userData['lastAuthAt'] != null)
                    _buildContactItem('تاريخ آخر تسجيل',
                        _formatTimestamp(userData['lastAuthAt'])),
                ]),

                const SizedBox(height: 10),

                // حالة الحساب الأساسي/المرتبط
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: contactInfo['isPrimaryAccount'] == true
                        ? Colors.green.withValues(alpha: 0.1)
                        : Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: contactInfo['isPrimaryAccount'] == true
                          ? Colors.green
                          : Colors.orange,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        contactInfo['isPrimaryAccount'] == true
                            ? Icons.check_circle
                            : Icons.link,
                        color: contactInfo['isPrimaryAccount'] == true
                            ? Colors.green
                            : Colors.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        contactInfo['isPrimaryAccount'] == true
                            ? 'هذا هو الحساب الأساسي'
                            : 'حساب مرتبط',
                        style: TextStyle(
                          color: contactInfo['isPrimaryAccount'] == true
                              ? Colors.green
                              : Colors.orange,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // أزرار الإدارة الإضافية
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _validateAccountIntegrity(uid, userData),
                        icon: const Icon(Icons.verified_user, size: 16),
                        label: const Text('التحقق من الحساب'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue.withValues(alpha: 0.2),
                          foregroundColor: Colors.blue,
                          side: BorderSide(
                              color: Colors.blue.withValues(alpha: 0.3)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _showAccountTrustScore(uid, userData),
                        icon: const Icon(Icons.security, size: 16),
                        label: const Text('درجة الثقة'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.purple.withValues(alpha: 0.2),
                          foregroundColor: Colors.purple,
                          side: BorderSide(
                              color: Colors.purple.withValues(alpha: 0.3)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('خطأ في جلب المعلومات: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  /// التحقق من سلامة الحساب
  Future<void> _validateAccountIntegrity(
      String uid, Map<String, dynamic> userData) async {
    try {
      final email = userData['email'] as String?;
      final phoneNumber = userData['phoneNumber'] as String?;

      if (email == null && phoneNumber == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('لا توجد معلومات كافية للتحقق'),
            backgroundColor: Colors.orange,
          ));
        }
        return;
      }

      final validation = await AntiFakeAccountService.validateAccount(
        email: email ?? 'unknown@example.com',
        phoneNumber: phoneNumber,
        name: userData['name'] as String?,
      );

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF0F1B25),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: accentGold, width: 0.5)),
          title: Row(
            children: [
              Icon(
                validation.isValid ? Icons.verified : Icons.warning,
                color: validation.isValid ? Colors.green : Colors.orange,
                size: 24,
              ),
              const SizedBox(width: 10),
              Text('نتيجة التحقق',
                  style: TextStyle(
                      color: accentGold, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: validation.isValid
                      ? Colors.green.withValues(alpha: 0.1)
                      : Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: validation.isValid ? Colors.green : Colors.orange,
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      validation.isValid ? Icons.check_circle : Icons.error,
                      color: validation.isValid ? Colors.green : Colors.orange,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      validation.isValid ? 'الحساب صالح' : 'يحتاج مراجعة',
                      style: TextStyle(
                        color:
                            validation.isValid ? Colors.green : Colors.orange,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('درجة الثقة: ${validation.trustScore}/100',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              if (validation.issues.isNotEmpty) ...[
                const Text('المشاكل المكتشفة:',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                ...validation.issues.map((issue) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Icon(
                            issue.severity == 'high'
                                ? Icons.error
                                : issue.severity == 'medium'
                                    ? Icons.warning
                                    : Icons.info,
                            color: issue.severity == 'high'
                                ? Colors.red
                                : issue.severity == 'medium'
                                    ? Colors.orange
                                    : Colors.blue,
                            size: 12,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(issue.message,
                                style: const TextStyle(
                                    color: Colors.white60, fontSize: 10)),
                          ),
                        ],
                      ),
                    )),
              ],
              if (validation.requiresManualReview) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: Colors.red.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.priority_high, color: Colors.red, size: 14),
                      SizedBox(width: 4),
                      Text('يتطلب مراجعة يدوية',
                          style: TextStyle(color: Colors.red, fontSize: 10)),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('خطأ في التحقق: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  /// عرض درجة ثقة الحساب
  Future<void> _showAccountTrustScore(
      String uid, Map<String, dynamic> userData) async {
    try {
      final email = userData['email'] as String?;
      final phoneNumber = userData['phoneNumber'] as String?;

      if (email == null && phoneNumber == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('لا توجد معلومات كافية'),
            backgroundColor: Colors.orange,
          ));
        }
        return;
      }

      final validation = await AntiFakeAccountService.validateAccount(
        email: email ?? 'unknown@example.com',
        phoneNumber: phoneNumber,
        name: userData['name'] as String?,
      );

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF0F1B25),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: accentGold, width: 0.5)),
          title: Row(
            children: [
              Icon(Icons.security, color: accentGold, size: 24),
              const SizedBox(width: 10),
              Text('درجة ثقة الحساب',
                  style: TextStyle(
                      color: accentGold, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // مؤشر درجة الثقة
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      validation.trustScore >= 70
                          ? Colors.green
                          : validation.trustScore >= 40
                              ? Colors.orange
                              : Colors.red,
                      validation.trustScore >= 70
                          ? Colors.green.withValues(alpha: 0.3)
                          : validation.trustScore >= 40
                              ? Colors.orange.withValues(alpha: 0.3)
                              : Colors.red.withValues(alpha: 0.3),
                    ],
                  ),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${validation.trustScore}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Text(
                        'درجة الثقة',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                validation.trustScore >= 70
                    ? 'حساب موثوق'
                    : validation.trustScore >= 40
                        ? 'حساب متوسط الثقة'
                        : 'حساب مشبوه',
                style: TextStyle(
                  color: validation.trustScore >= 70
                      ? Colors.green
                      : validation.trustScore >= 40
                          ? Colors.orange
                          : Colors.red,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'يتم حساب درجة الثقة بناءً على عدة عوامل including:',
                style: TextStyle(color: Colors.white38, fontSize: 10),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              const Text(
                '• صحة البريد الإلكتروني\n• صحة رقم الهاتف\n• التحقق من الأسماء المشبوهة\n• سجل النشاط',
                style: TextStyle(color: Colors.white24, fontSize: 9),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('خطأ: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  Widget _buildContactSection(String title, List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                color: accentGold, fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...items,
      ],
    );
  }

  Widget _buildContactItem(String label, String value, {bool isStatus = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label,
                style: const TextStyle(color: Colors.white38, fontSize: 11)),
          ),
          Expanded(
            child: Text(value,
                style: TextStyle(
                  color: isStatus
                      ? (value.contains('نشط') ? Colors.green : Colors.red)
                      : Colors.white70,
                  fontSize: 11,
                  fontWeight: isStatus ? FontWeight.bold : FontWeight.normal,
                )),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return 'غير متوفر';

    DateTime dateTime;
    if (timestamp is Timestamp) {
      dateTime = timestamp.toDate();
    } else if (timestamp is DateTime) {
      dateTime = timestamp;
    } else {
      return 'غير متوفر';
    }

    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  /// بناء قسم الحسابات المرتبطة
  List<Widget> _buildLinkedProvidersSection(
      Map<String, dynamic> linkedProviders) {
    if (linkedProviders.isEmpty) return [];

    return [
      _buildContactSection('الحسابات المرتبطة', [
        ...linkedProviders.entries.map((entry) {
          final provider = entry.key;
          final providerData = entry.value is Map
              ? Map<String, dynamic>.from(entry.value as Map)
              : <String, dynamic>{};
          return _buildContactItem(
            _getProviderDisplayName(provider),
            'معرف: ${providerData['uid'] ?? 'غير متوفر'}',
          );
        }),
      ]),
      const Divider(color: Colors.white10, height: 20),
    ];
  }

  Widget _buildContactAction(
    String label,
    String actionLabel,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 8),
              Text(
                actionLabel,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleUserActivation(
      String uid, Map<String, dynamic> userData) async {
    final hasPermission = await _checkAdminPermissions();
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('ليس لديك صلاحية لتغيير حالة الحساب'),
            backgroundColor: Colors.red));
      }
      return;
    }

    final currentStatus = userData['isActive'] ?? true;
    final newStatus = !currentStatus;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'isActive': newStatus});

      await NotificationsService.notifyRoyalGrant(
        userId: uid,
        title: newStatus
            ? 'تم تفعيل حسابك ✅'
            : 'تم تعطيل حسابك مؤقتاً ⏸️',
        body: newStatus
            ? 'قام الديوان الملكي بإعادة تفعيل حسابك. يمكنك استخدام التطبيق بشكل طبيعي.'
            : 'قام الديوان الملكي بتعطيل حسابك مؤقتاً. تواصل مع الإدارة لمزيد من المعلومات.',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(newStatus ? 'تم تفعيل الحساب ✅' : 'تم تعطيل الحساب ❌'),
          backgroundColor: newStatus ? Colors.green : Colors.orange,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('فشل تغيير الحالة: $e'), backgroundColor: Colors.red));
      }
    }
  }

  String _getProviderDisplayName(String provider) {
    switch (provider) {
      case 'google':
        return 'Google';
      case 'facebook':
        return 'Facebook';
      case 'phone':
        return 'رقم الهاتف';
      case 'email':
        return 'البريد الإلكتروني';
      default:
        return provider;
    }
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F1B25),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: accentGold, width: 0.5)),
        title: Text('تصفية متقدمة',
            style: TextStyle(color: accentGold, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('الحالة:',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _filterOption('الكل', _filterStatus == null,
                      () => setState(() => _filterStatus = null)),
                  _filterOption('نشط', _filterStatus == 'active',
                      () => setState(() => _filterStatus = 'active')),
                  _filterOption('محظور', _filterStatus == 'banned',
                      () => setState(() => _filterStatus = 'banned')),
                ],
              ),
              const SizedBox(height: 16),
              const Text('الرتبة:',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _filterOption('الكل', _filterRole == null,
                      () => setState(() => _filterRole = null)),
                  _filterOption('مسؤول', _filterRole == 'admin',
                      () => setState(() => _filterRole = 'admin')),
                  _filterOption('مستخدم', _filterRole == 'user',
                      () => setState(() => _filterRole = 'user')),
                  _filterOption('مالك', _filterRole == 'owner',
                      () => setState(() => _filterRole = 'owner')),
                ],
              ),
              const SizedBox(height: 16),
              const Text('تاريخ التسجيل:',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _filterOption('الكل', _filterDateRange == null,
                      () => setState(() => _filterDateRange = null)),
                  _filterOption('اليوم', _filterDateRange == 'today',
                      () => setState(() => _filterDateRange = 'today')),
                  _filterOption('هذا الأسبوع', _filterDateRange == 'week',
                      () => setState(() => _filterDateRange = 'week')),
                  _filterOption('هذا الشهر', _filterDateRange == 'month',
                      () => setState(() => _filterDateRange = 'month')),
                ],
              ),
              const SizedBox(height: 16),
              const Text('الحد الأدنى للرصيد:',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              TextField(
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'أدخل المبلغ',
                  hintStyle: const TextStyle(color: Colors.white24),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (v) => setState(() => _minBalance = int.tryParse(v)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('إغلاق', style: TextStyle(color: Colors.white38))),
          TextButton(
              onPressed: () {
                setState(() {
                  _filterStatus = null;
                  _filterRole = null;
                  _filterDateRange = null;
                  _minBalance = null;
                });
                Navigator.pop(ctx);
              },
              child: const Text('مسح الفلاتر',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

  Widget _filterOption(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? accentGold.withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? accentGold : Colors.white12),
        ),
        child: Text(label,
            style: TextStyle(
                color: isSelected ? accentGold : Colors.white70, fontSize: 11)),
      ),
    );
  }

  Widget _filterChip(String label, VoidCallback onRemove) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accentGold.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(color: accentGold, fontSize: 10)),
          const SizedBox(width: 4),
          InkWell(
            onTap: onRemove,
            child: Icon(Icons.close, size: 12, color: accentGold),
          ),
        ],
      ),
    );
  }

  String _getFilterStatusLabel(String status) {
    switch (status) {
      case 'active':
        return 'نشط';
      case 'banned':
        return 'محظور';
      default:
        return status;
    }
  }

  String _getFilterRoleLabel(String role) {
    switch (role) {
      case 'admin':
        return 'مسؤول';
      case 'user':
        return 'مستخدم';
      case 'owner':
        return 'مالك';
      default:
        return role;
    }
  }

  String _getFilterDateLabel(String range) {
    switch (range) {
      case 'today':
        return 'اليوم';
      case 'week':
        return 'هذا الأسبوع';
      case 'month':
        return 'هذا الشهر';
      default:
        return range;
    }
  }

  bool _applyFilters(Map<String, dynamic> data) {
    // تصفية الحالة
    if (_filterStatus != null) {
      final isBanned = data['isBanned'] ?? false;
      if (_filterStatus == 'active' && isBanned) return false;
      if (_filterStatus == 'banned' && !isBanned) return false;
    }

    // تصفية الرتبة
    if (_filterRole != null) {
      final role = data['role'] ?? 'user';
      if (role != _filterRole) return false;
    }

    // تصفية التاريخ - لا تتطلب createdAt إذا لم يتم اختيار فلتر تاريخ
    if (_filterDateRange != null && _filterDateRange != 'all') {
      final createdAt = data['createdAt'] as Timestamp?;
      if (createdAt == null) return false; // فقط إذا تم اختيار فلتر تاريخ
      final date = createdAt.toDate();
      final now = DateTime.now();

      if (_filterDateRange == 'today') {
        if (date.day != now.day ||
            date.month != now.month ||
            date.year != now.year) {
          return false;
        }
      } else if (_filterDateRange == 'week') {
        final weekAgo = now.subtract(const Duration(days: 7));
        if (date.isBefore(weekAgo)) return false;
      } else if (_filterDateRange == 'month') {
        final monthAgo = now.subtract(const Duration(days: 30));
        if (date.isBefore(monthAgo)) return false;
      }
    }

    // تصفية الرصيد
    if (_minBalance != null) {
      final balance = ((data['stars'] ?? data['stars'] ?? 0) as num).toInt();
      if (balance < _minBalance!) return false;
    }

    return true;
  }

  Widget _statItem(String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                color: color, fontSize: 16, fontWeight: FontWeight.bold)),
        Text(label,
            style: const TextStyle(color: Colors.white38, fontSize: 10)),
      ],
    );
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(1)}K';
    }
    return number.toString();
  }

  Future<void> _exportUsersData(List<QueryDocumentSnapshot> users) async {
    try {
      final csvData = StringBuffer();
      csvData.writeln('ID,Name,Email,Role,Stars,Points,IsBanned,CreatedAt');

      for (var userDoc in users) {
        final data = userDoc.data() as Map<String, dynamic>;
        final id = userDoc.id;
        final name = (data['name'] ?? '').toString().replaceAll(',', ' ');
        final email = (data['email'] ?? '').toString().replaceAll(',', ' ');
        final role = data['role'] ?? 'user';
        final stars = data['stars'] ?? 0;
        final points = data['points'] ?? 0;
        final isBanned = data['isBanned'] ?? false;
        final createdAt = data['createdAt'] as Timestamp?;
        final date = createdAt?.toDate() ?? DateTime.now();

        csvData
            .writeln('$id,$name,$email,$role,$stars,$points,$isBanned,$date');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم تصدير البيانات بنجاح ✅'),
            backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('خطأ في التصدير: $e'), backgroundColor: Colors.red));
      }
    }
  }
}

class _AddVoiceRoomDialog extends StatefulWidget {
  final String uid;
  final String userName;
  final String ownerShortId;
  final Color accentGold;

  const _AddVoiceRoomDialog({
    required this.uid,
    required this.userName,
    required this.ownerShortId,
    required this.accentGold,
  });

  @override
  State<_AddVoiceRoomDialog> createState() => _AddVoiceRoomDialogState();
}

class _AddVoiceRoomDialogState extends State<_AddVoiceRoomDialog> {
  final TextEditingController _roomNameController = TextEditingController();
  XFile? _selectedImage;
  Uint8List? _selectedImageBytes;
  bool _isSaving = false;

  @override
  void dispose() {
    _roomNameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (image != null && mounted) {
      final bytes = kIsWeb ? await image.readAsBytes() : null;
      setState(() {
        _selectedImage = image;
        _selectedImageBytes = bytes;
      });
    }
  }

  Future<void> _save() async {
    final roomName = _roomNameController.text.trim();
    if (roomName.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      String? imageUrl;
      if (_selectedImage != null) {
        try {
          imageUrl = await StorageService.uploadRoomImage(
            kIsWeb ? _selectedImage! : File(_selectedImage!.path),
          );
        } catch (error) {
          debugPrint('Room image upload failed, using default image: $error');
        }
      }
      await FirebaseFirestore.instance.collection('rooms').add({
        'ownerId': widget.uid,
        'creatorId': widget.uid,
        'ownerShortId': widget.ownerShortId,
        'ownerName': widget.userName,
        'name': roomName,
        'description': 'غرفة صوتية عادية للمستخدم',
        'image': imageUrl ?? 'assets/images/room_party.jpg',
        'membersCount': 1,
        'maxSeats': 8,
        'micsCount': 8,
        'micMode': '4-4',
        'isPrivate': false,
        'isVipRoom': false,
        'isVerified': false,
        'requireMicApproval': true,
        'moderators': [],
        'lockedSeats': [],
        'createdAt': FieldValue.serverTimestamp(),
      });
      await NotificationsService.notifyRoyalGrant(
        userId: widget.uid,
        title: 'غرفة صوتية جديدة لك 🎙️',
        body:
            'قام الديوان الملكي بإنشاء غرفة صوتية باسم "$roomName" وإضافتها إلى حسابك.',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إضافة الغرفة: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0F1B25),
      title: Text('إضافة غرفة صوتية لـ ${widget.userName}',
          style: TextStyle(color: widget.accentGold, fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _roomNameController,
              enabled: !_isSaving,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'اسم الغرفة',
                labelStyle: TextStyle(color: Colors.white54),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _isSaving ? null : _pickImage,
              icon: const Icon(Icons.image, color: Colors.amber),
              label: Text(
                _selectedImage == null ? 'إضافة صورة الغرفة' : 'تغيير الصورة',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            if (_selectedImage != null) ...[
              const SizedBox(height: 10),
              if (_selectedImageBytes != null)
                Image.memory(_selectedImageBytes!,
                    height: 100, fit: BoxFit.cover)
              else if (!kIsWeb)
                Image.file(File(_selectedImage!.path),
                    height: 100, fit: BoxFit.cover),
            ],
            const SizedBox(height: 10),
            const Text('سيتم إنشاء غرفة عادية بـ 8 مايكات',
                style: TextStyle(color: Colors.white54)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          style: ElevatedButton.styleFrom(backgroundColor: widget.accentGold),
          child: const Text('إضافة الغرفة', style: TextStyle(color: Colors.black)),
        ),
      ],
    );
  }
}

class _ActionItemWrapper extends StatelessWidget {
  final Widget child;
  final bool show;
  const _ActionItemWrapper({required this.child, required this.show});
  @override
  Widget build(BuildContext context) => show ? child : const SizedBox.shrink();
}
