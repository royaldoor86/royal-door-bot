import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

class AdminHarvestWalletMgmtPage extends StatefulWidget {
  const AdminHarvestWalletMgmtPage({super.key});

  @override
  State<AdminHarvestWalletMgmtPage> createState() =>
      _AdminHarvestWalletMgmtPageState();
}

class _AdminHarvestWalletMgmtPageState
    extends State<AdminHarvestWalletMgmtPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Color goldColor = const Color(0xFFD4AF37);
  final Color bgColor = const Color(0xFF0A1F1C);
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _canResetWallet = false;

  @override
  void initState() {
    super.initState();
    _loadOwnerPermission();
  }

  Future<void> _loadOwnerPermission() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final uid = user.uid;
    final snapshot = await _db.collection('users').doc(uid).get();
    final data = snapshot.data() ?? <String, dynamic>{};
    if (!mounted) return;
    const allowedRoles = [
      'admin',
      'owner',
      'developer',
      'manager',
      'super_admin',
    ];
    const allowedEmails = {
      'royaldoor86@gmail.com',
      'doorty86@gmail.com',
      'amjidhadi96@gmail.com',
      'shahadhadi.h@gmail.com',
    };
    final email = user.email?.toLowerCase() ?? '';
    setState(() {
      _canResetWallet = data['isAdmin'] == true ||
          data['isOwner'] == true ||
          allowedRoles.contains(data['role']?.toString() ?? '') ||
          allowedEmails.contains(email);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: const Color(0xFF051211),
          title: Text('محفظة الولاء الملكي',
              style: TextStyle(color: goldColor, fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.search, color: Colors.white70),
              onPressed: () => _showSearchDialog(),
            ),
          ],
        ),
        body: StableStreamBuilder<QuerySnapshot>(
          stream: _db.collection('users').snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final users = snapshot.data!.docs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              final name = data['name']?.toString().toLowerCase() ?? '';
              final royalId = data['royalId']?.toString().toLowerCase() ?? '';
              final query = _searchQuery.toLowerCase();
              return name.contains(query) || royalId.contains(query);
            }).toList();

            if (users.isEmpty) {
              return Center(
                child: Text(
                  _searchQuery.isEmpty
                      ? 'لا يوجد مستخدمون'
                      : 'لا توجد نتائج للبحث',
                  style: const TextStyle(color: Colors.white54),
                ),
              );
            }

            return GridView.builder(
              padding: const EdgeInsets.all(15),
              gridDelegate: adminGridDelegate(context,
                  childAspectRatio: 0.95, spacing: 10),
              itemCount: users.length,
              itemBuilder: (context, index) {
                final userDoc = users[index];
                final data = userDoc.data() as Map<String, dynamic>;
                final loyaltyGems = _parseDouble(data['loyaltyGems']);
                final loyaltyDinar = _parseDouble(data['loyaltyDinarBalance']);

                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: goldColor.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: goldColor.withValues(alpha: 0.1),
                            backgroundImage:
                                (data['profilePic'] ?? '').isNotEmpty
                                    ? NetworkImage(data['profilePic'])
                                    : null,
                            child: (data['profilePic'] ?? '').isEmpty
                                ? Icon(Icons.person, color: goldColor)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              data['name'] ?? 'مستخدم جديد',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'ID: ${data['royalId'] ?? userDoc.id.substring(0, 8)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 10),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          _miniStat(
                              Icons.diamond,
                              "${loyaltyGems.toStringAsFixed(0)} جوهرة",
                              Colors.amberAccent),
                          _miniStat(
                              Icons.currency_exchange,
                              "${loyaltyDinar.toStringAsFixed(0)} د.ع",
                              Colors.lightGreenAccent),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (_canResetWallet)
                            IconButton(
                              tooltip: 'تصفير محفظة الولاء',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(),
                              padding: EdgeInsets.zero,
                              icon: const Icon(Icons.restart_alt_rounded,
                                  color: Colors.redAccent, size: 22),
                              onPressed: () => _confirmResetLoyaltyWallet(
                                userDoc.id,
                                data['name']?.toString() ?? 'مستخدم',
                                data,
                              ),
                            ),
                          IconButton(
                            tooltip: 'شحن أو خصم الولاء',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(),
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.add_circle_outline_rounded,
                                color: Colors.greenAccent, size: 26),
                            onPressed: () => _showAdjustDialog(
                                userDoc.id, data['name'] ?? 'مستخدم', data),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _miniStat(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 12),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(
                color: color.withValues(alpha: 0.9),
                fontSize: 10,
                fontWeight: FontWeight.bold)),
      ],
    );
  }

  Future<void> _confirmResetLoyaltyWallet(
    String userId,
    String userName,
    Map<String, dynamic> userData,
  ) async {
    final currentGems = _parseDouble(userData['loyaltyGems']);
    final currentDinar = _parseDouble(userData['loyaltyDinarBalance']);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF0F1B25),
        title: const Text(
          'تصفير محفظة الولاء؟',
          style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'سيتم تصفير جواهر الولاء (${currentGems.toStringAsFixed(0)}) والدينار (${currentDinar.toStringAsFixed(0)}) للمستخدم $userName، وإنهاء باقاته النشطة مع حفظها في السجل. لا يمكن التراجع عن العملية.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('تصفير المحفظة'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Colors.amberAccent),
      ),
    );
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('adminResetLoyaltyData')
          .call(<String, dynamic>{'userId': userId});
      if (!mounted) return;
      Navigator.pop(context);
      final data = Map<String, dynamic>.from(result.data as Map);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'تم التصفير. أُنهيت ${data['deletedPackages'] ?? 0} باقة نشطة وأُرسل إشعار للمستخدم.',
        ),
        backgroundColor: Colors.green,
      ));
    } catch (error) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('تعذر تصفير الولاء: $error'),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  void _showSearchDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF051211),
        title: Text('البحث عن مستخدم', style: TextStyle(color: goldColor)),
        content: TextField(
          controller: _searchController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'اسم المستخدم أو الآيدي الملكي',
            hintStyle: const TextStyle(color: Colors.white54),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: goldColor.withValues(alpha: 0.5)),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: goldColor),
            ),
          ),
          onChanged: (value) => setState(() => _searchQuery = value),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _searchQuery = '';
                _searchController.clear();
              });
              Navigator.pop(ctx);
            },
            child: const Text('مسح البحث',
                style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(backgroundColor: goldColor),
            child: const Text('إغلاق', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _showAdjustDialog(
      String userId, String userName, Map<String, dynamic> userData) {
    final amountController = TextEditingController();
    final reasonController = TextEditingController();
    String selectedWallet = 'loyaltyGems';
    String operationType = 'increase'; // increase, decrease
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, dialogSetState) {
          double currentBalance = 0;
          String currencyName = "";

          if (selectedWallet == 'loyaltyDinar') {
            currentBalance = _parseDouble(userData['loyaltyDinarBalance'] ?? 0);
            currencyName = "د.ع الولاء";
          } else if (selectedWallet == 'loyaltyGems') {
            currentBalance = _parseDouble(userData['loyaltyGems'] ?? 0);
            currencyName = "جوهرة الولاء";
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF0F1B25),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
                side: BorderSide(color: goldColor, width: 0.5)),
            title: Text(
              'محفظة الولاء الملكي: $userName',
              style: TextStyle(
                  color: goldColor, fontSize: 16, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    alignment: WrapAlignment.center,
                    children: [
                      _choiceChip('جواهر الولاء', 'loyaltyGems', selectedWallet,
                          (v) => dialogSetState(() => selectedWallet = v)),
                      _choiceChip(
                          'دينار الولاء',
                          'loyaltyDinar',
                          selectedWallet,
                          (v) => dialogSetState(() => selectedWallet = v)),
                    ],
                  ),
                  const Divider(color: Colors.white10, height: 25),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _opBtn(
                          'شحن',
                          'increase',
                          operationType,
                          Colors.green,
                          () =>
                              dialogSetState(() => operationType = 'increase')),
                      const SizedBox(width: 10),
                      _opBtn(
                          'خصم',
                          'decrease',
                          operationType,
                          Colors.red,
                          () =>
                              dialogSetState(() => operationType = 'decrease')),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'الرصيد الحالي: ${currentBalance.toStringAsFixed(0)} $currencyName',
                    style: TextStyle(
                        color: goldColor.withValues(alpha: 0.8), fontSize: 13),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'المبلغ المراد تعديله',
                      labelStyle:
                          const TextStyle(color: Colors.white38, fontSize: 12),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15)),
                      prefixIcon:
                          const Icon(Icons.stars_rounded, color: Colors.amber),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'سبب العملية (اختياري)',
                      labelStyle:
                          const TextStyle(color: Colors.white38, fontSize: 12),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15)),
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
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final amt =
                            double.tryParse(amountController.text.trim());
                        if (amt == null ||
                            !amt.isFinite ||
                            amt <= 0 ||
                            amt % 1 != 0) {
                          ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('أدخل مبلغاً صحيحاً كاملاً أكبر من صفر'),
                          ));
                          return;
                        }

                        final operation = operationType;
                        dialogSetState(() => isSubmitting = true);
                        try {
                          final callable = FirebaseFunctions.instanceFor(
                                  region: 'us-central1')
                              .httpsCallable('adjustLoyaltyWallet');
                          await callable.call(<String, dynamic>{
                            'userId': userId,
                            'wallet': selectedWallet == 'loyaltyGems'
                                ? 'gems'
                                : 'dinar',
                            'operation': operation,
                            'amount': amt,
                            'reason': reasonController.text.trim().isEmpty
                                ? 'تعديل إداري من الديوان الملكي'
                                : reasonController.text.trim(),
                          });

                          if (mounted && ctx.mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(this.context)
                                .showSnackBar(const SnackBar(
                              content: Text('تم تحديث المحفظة بنجاح ✅'),
                              backgroundColor: Colors.green,
                            ));
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            dialogSetState(() => isSubmitting = false);
                            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                              content: Text('تعذر تحديث المحفظة: $e'),
                              backgroundColor: Colors.red,
                            ));
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      operationType == 'increase' ? Colors.green : Colors.red,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        operationType == 'increase'
                            ? 'تأكيد الشحن'
                            : 'تأكيد الخصم',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _choiceChip(
      String label, String value, String current, Function(String) onSel) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 10)),
      selected: current == value,
      onSelected: (s) => onSel(value),
      selectedColor: goldColor.withValues(alpha: 0.3),
      labelStyle:
          TextStyle(color: current == value ? goldColor : Colors.white54),
    );
  }

  Widget _opBtn(String label, String type, String current, Color color,
      VoidCallback onTap) {
    bool isSel = current == type;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSel ? color.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSel ? color : Colors.white12),
        ),
        child: Text(label,
            style: TextStyle(
                color: isSel ? color : Colors.white38,
                fontWeight: FontWeight.bold,
                fontSize: 11)),
      ),
    );
  }

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }
}
