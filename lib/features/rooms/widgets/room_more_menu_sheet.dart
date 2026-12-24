import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../../widgets/point_apple_icon.dart';
import '../../../widgets/purchase_feedback.dart';
import 'battle_setup_sheet.dart';
import 'room_theme_shop_sheet.dart';
import 'room_settings_sheet.dart';
import 'room_statistics_sheet.dart';
import 'room_user_ranking_sheet.dart';
import 'battle_leaderboard_sheet.dart';
import 'custom_notifications_sheet.dart';
import 'room_gift_log_sheet.dart';
import 'mic_modes_sheet.dart';
import 'room_report_sheet.dart';
import '../../store_page.dart';

class RoomMoreMenuSheet extends StatefulWidget {
  final String roomId;
  final String roomName;
  final String? roomImage;
  final String? ownerId;
  final bool hasPower;
  final Map<String, dynamic>? moderatorPermissions;
  final bool isBattleActive;
  final String micMode;
  final bool noiseReduction;
  final bool eyeComfort;
  final Function(bool) onNoiseReductionChanged;
  final Function(bool) onEyeComfortChanged;
  final VoidCallback onEndBattle;
  final VoidCallback? onFixAudio;
  final VoidCallback? onShowGames;
  final VoidCallback? onShowRoyalWatch;
  final List<Widget>? extraWidgets;
  final VoidCallback? onShowLeaderboard; // إضافة الكولباك هنا

  const RoomMoreMenuSheet({
    super.key,
    required this.roomId,
    required this.roomName,
    this.roomImage,
    this.ownerId,
    required this.hasPower,
    this.moderatorPermissions,
    required this.isBattleActive,
    required this.micMode,
    required this.noiseReduction,
    required this.eyeComfort,
    required this.onNoiseReductionChanged,
    required this.onEyeComfortChanged,
    required this.onEndBattle,
    this.onFixAudio,
    this.onShowGames,
    this.onShowRoyalWatch,
    this.extraWidgets,
    this.onShowLeaderboard, // إضافة الكولباك هنا
  });

  @override
  State<RoomMoreMenuSheet> createState() => _RoomMoreMenuSheetState();
}

class _RoomMoreMenuSheetState extends State<RoomMoreMenuSheet> {
  late bool _localNoise;
  late bool _localEye;
  String? _roomPassword;
  bool _isLockPurchased = false;
  bool _isRoyalWatchPurchased = false;
  List<String> _admins = [];
  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');

  bool _can(String key) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    // المالك والأدمن لهم كل الصلاحيات
    if (widget.ownerId == uid || _admins.contains(uid)) return true;
    // غير أصحاب الصلاحيات (ليسوا مشرفين) لا يحق لهم استخدام هذه الأدوات
    if (!widget.hasPower) return false;
    // المشرفون يحتاجون الصلاحية المحددة
    return widget.moderatorPermissions?[key] ?? false;
  }

  @override
  void initState() {
    super.initState();
    _localNoise = widget.noiseReduction;
    _localEye = widget.eyeComfort;
    _fetchRoomData();
  }

  void _fetchRoomData() async {
    final doc = await FirebaseFirestore.instance
        .collection('rooms')
        .doc(widget.roomId)
        .get();
    if (doc.exists) {
      if (mounted) {
        setState(() {
          final data = doc.data();
          _roomPassword = data?['password'];
          _isLockPurchased = data?['isLockPurchased'] ?? false;
          _isRoyalWatchPurchased = data?['isRoyalWatchPurchased'] ?? false;
          _admins = List<String>.from(data?['admins'] ?? []);
        });
      }
    }
  }

  void _showMicModesMenu() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => MicModesSheet(
        roomId: widget.roomId,
        currentMode: widget.micMode,
      ),
    );
  }

  void _shareRoom() {
    final String shareText = '''
🔥 انضم الآن إلى غرفة "${widget.roomName}" في رويال دور!
🎙️ دردشة صوتية، هدايا، ومعارك حماسية PK.

✅ إذا كان لديك التطبيق، انقر للولوج مباشرة:
royaldoor://room/${widget.roomId}

📥 إذا لم يكن لديك التطبيق، حمله الآن من هنا:
https://play.google.com/store/apps/details?id=com.royaldoor.live
''';
    Share.share(shareText, subject: 'دعوة للانضمام إلى رويال دور 👑');
  }

  void _showLockRoomDialog() {
    final controller = TextEditingController(text: _roomPassword);
    bool isSaving = false;
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1A242F),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('قفل الغرفة بنمط ملكي',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                  'أدخل رقم سري لمنع الدخول غير المصرح به، اتركه فارغاً لفتح الغرفة.',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
              if (!_isLockPurchased) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('تكلفة تفعيل القفل: 25000 نقطة',
                          style: TextStyle(
                              color: Colors.amber,
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                      SizedBox(width: 4),
                      PointAppleIcon(size: 16),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                    fontSize: 20),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  hintText: '----',
                  hintStyle: const TextStyle(color: Colors.white24),
                  enabledBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: Colors.amber),
                      borderRadius: BorderRadius.circular(15)),
                  focusedBorder: OutlineInputBorder(
                      borderSide:
                          const BorderSide(color: Colors.amber, width: 2),
                      borderRadius: BorderRadius.circular(15)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء',
                    style: TextStyle(color: Colors.white54))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15))),
              onPressed: isSaving
                  ? null
                  : () async {
                      setDialogState(() => isSaving = true);
                      String pass = controller.text.trim();
                      // لا يوجد قفل أصلاً ولا كلمة مرور للحفظ — لا شيء نفعله
                      if (pass.isEmpty && _roomPassword == null) {
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                        return;
                      }
                      final bool willPurchase =
                          pass.isNotEmpty && !_isLockPurchased;
                      try {
                        if (willPurchase) {
                          await _functions
                              .httpsCallable('purchaseRoomLock')
                              .call({
                            'roomId': widget.roomId,
                            'password': pass,
                          });
                        } else {
                          await FirebaseFirestore.instance
                              .collection('rooms')
                              .doc(widget.roomId)
                              .update({
                            'password': pass.isEmpty ? null : pass,
                          });
                        }
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext)
                              .showSnackBar(SnackBar(
                                  content: Text(pass.isEmpty
                                      ? 'تم فتح الغرفة 🔓'
                                      : willPurchase
                                          ? 'تم قفل الغرفة وخصم 25000 نقطة 🔒'
                                          : 'تم قفل الغرفة بنجاح 🔒')));
                          Navigator.pop(dialogContext);
                        }
                      } catch (e) {
                        setDialogState(() => isSaving = false);
                        if (dialogContext.mounted) {
                          showPurchaseError(dialogContext, e,
                              fallback: 'فشل حفظ القفل', currency: 'points');
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.black))
                  : const Text('حفظ',
                      style: TextStyle(
                          color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _onRoyalWatchTap() {
    if (_isRoyalWatchPurchased) {
      Navigator.pop(context);
      widget.onShowRoyalWatch?.call();
      return;
    }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    final perms = widget.moderatorPermissions ?? {};
    final canPurchase = widget.ownerId == uid ||
        _admins.contains(uid) ||
        (widget.hasPower &&
            (perms['canManageActivities'] == true ||
                perms['canControlWatch'] == true));

    if (!canPurchase) {
      _showRoyalWatchLockedInfo();
      return;
    }
    _showRoyalWatchPurchaseDialog();
  }

  void _showRoyalWatchLockedInfo() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.ondemand_video, color: Color(0xFFEC4899)),
            SizedBox(width: 8),
            Text('Royal Watch 👑',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'المشاهدة الجماعية ميزة مدفوعة داخل الغرف.\n'
          'تكلفة التفعيل: 50000 نقطة تُخصم من المالك مرة واحدة فقط.\n\n'
          'تواصل مع مالك الغرفة أو مشرف يملك صلاحية التحكم لتفعيلها.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسناً', style: TextStyle(color: Colors.white54)),
          ),
        ],
      ),
    );
  }

  void _showRoyalWatchPurchaseDialog() {
    var isSaving = false;
    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1A242F),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('تفعيل Royal Watch 👑',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ستتيح هذه الميزة لجميع أعضاء الغرفة مشاهدة فيديوهات YouTube معاً داخل الغرفة، مع استمرار الصوت والمحادثة.\n\n'
                'التكلفة تُخصم مرة واحدة فقط وتبقى الميزة مفعّلة دائماً.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEC4899).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: const Color(0xFFEC4899).withValues(alpha: 0.3)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('تكلفة التفعيل: 50000 نقطة',
                        style: TextStyle(
                            color: Color(0xFFEC4899),
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                    SizedBox(width: 4),
                    PointAppleIcon(size: 16),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEC4899),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15)),
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      setDialogState(() => isSaving = true);
                      try {
                        await _functions
                            .httpsCallable('purchaseRoyalWatch')
                            .call({'roomId': widget.roomId});
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'تم تفعيل Royal Watch وخصم 50000 نقطة 👑')));
                          Navigator.pop(dialogContext);
                          if (context.mounted) {
                            Navigator.pop(context);
                            widget.onShowRoyalWatch?.call();
                          }
                        }
                      } catch (e) {
                        setDialogState(() => isSaving = false);
                        if (dialogContext.mounted) {
                          showPurchaseError(dialogContext, e,
                              fallback: 'فشل تفعيل Royal Watch',
                              currency: 'points');
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('تفعيل',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _callMembers() async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('استدعاء ملكي',
            style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        content: const Text(
            'هل تريد إرسال نداء لجميع الأعضاء والمنظمين للانضمام إلى الغرفة الآن؟',
            style: TextStyle(color: Colors.white70, fontSize: 14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15))),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إرسال النداء',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final membersSnap = await FirebaseFirestore.instance
          .collection('rooms')
          .doc(widget.roomId)
          .collection('members')
          .get();
      final batch = FirebaseFirestore.instance.batch();
      final currentUserName =
          FirebaseAuth.instance.currentUser?.displayName ?? 'المالك';

      for (var doc in membersSnap.docs) {
        if (doc.id == FirebaseAuth.instance.currentUser?.uid) continue;
        final notifRef = FirebaseFirestore.instance
            .collection('notifications')
            .doc(doc.id)
            .collection('items')
            .doc();
        batch.set(notifRef, {
          'type': 'room_call',
          'roomId': widget.roomId,
          'roomName': widget.roomName,
          'senderName': currentUserName,
          'timestamp': FieldValue.serverTimestamp(),
          'message':
              'يدعوكم للانضمام إلى غرفة ${widget.roomName} 🎙️ أسرعوا بالحضور!',
        });
      }
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم إرسال النداء الملكي لجميع الأعضاء 📢'),
            backgroundColor: Colors.orange));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('فشل إرسال النداء ❌'),
            backgroundColor: Colors.redAccent));
      }
    }
  }

  void _showSettingsMenu() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          RoomSettingsSheet(
              roomId: widget.roomId,
              hasPower: widget.hasPower,
              moderatorPermissions: widget.moderatorPermissions,
              onFixAudio: widget.onFixAudio,
              onNoiseReductionChanged: widget.onNoiseReductionChanged),
    );
  }

  void _showRoomStatistics() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => RoomStatisticsSheet(roomId: widget.roomId),
    );
  }

  void _showRoomUserRanking() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => RoomUserRankingSheet(roomId: widget.roomId),
    );
  }

  void _showBattleLeaderboard() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const BattleLeaderboardSheet(),
    );
  }

  void _showCustomNotifications() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CustomNotificationsSheet(roomId: widget.roomId),
    );
  }

  void _showGiftSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => RoomGiftLogSheet(roomId: widget.roomId),
    );
  }

  void _showReportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          RoomReportSheet(roomId: widget.roomId, roomName: widget.roomName),
    );
  }

  void _fixAudioLogic() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F1B25),
        title: const Text('إصلاح مشكلات الصوت 🛠️',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        content: const Text(
          'سيقوم النظام بإعادة تهيئة محرك الصوت لحل أي مشاكل في الصدى أو انقطاع الصوت. هل تريد المتابعة؟',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child:
                  const Text('إلغاء', style: TextStyle(color: Colors.white38))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.cyan),
            onPressed: () {
              Navigator.pop(context);
              if (widget.onFixAudio != null) widget.onFixAudio!();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('تمت إعادة تهيئة الصوت بنجاح ✅'),
                backgroundColor: Colors.green,
              ));
            },
            child:
                const Text('إصلاح الآن', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _showGamesSelector() {
    if (widget.onShowGames != null) {
      widget.onShowGames!();
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isBattle = widget.isBattleActive;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: const Color(0xFF0F1B25),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2)),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _quickActionItem(
                            Icons.card_giftcard, 'إعدادات الهدايا', Colors.cyan,
                            onTap: _showGiftSettings),
                        _quickActionItem(
                            Icons.graphic_eq, 'تقليل الضوضاء', Colors.teal,
                            hasSwitch: true,
                            switchVal: _localNoise, onChanged: (v) {
                          setState(() => _localNoise = v);
                          widget.onNoiseReductionChanged(v);
                        }),
                        _quickActionItem(
                            Icons.mic_none, 'مشكلات الصوت', Colors.cyan,
                            onTap: _fixAudioLogic),
                        _quickActionItem(Icons.reply, 'مشاركة', Colors.blueGrey,
                            onTap: _shareRoom),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 80,
                        margin: const EdgeInsets.only(left: 10),
                        child: _quickActionItem(
                            Icons.nightlight_round, 'راحة العين', Colors.blue,
                            hasSwitch: true,
                            switchVal: _localEye, onChanged: (v) {
                          setState(() => _localEye = v);
                          widget.onEyeComfortChanged(v);
                        }),
                      ),
                    ),
                    const SizedBox(height: 15),
                    if (widget.extraWidgets != null) ...widget.extraWidgets!,
                    const SizedBox(height: 15),
                    _sectionHeader('إعدادات الغرفة'),
                    const SizedBox(height: 15),
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 20,
                      crossAxisSpacing: 10,
                      children: [
                        if (widget.hasPower)
                          _buildGridItem(
                              Icons.mic, 'نمط المايكات', Colors.orange,
                              onTap: () {
                            if (!_can('canManageMic')) {
                              _showNoPerm();
                              return;
                            }
                            Navigator.pop(context);
                            _showMicModesMenu();
                          }),
                        _buildGridItem(
                            Icons.videogame_asset, 'الألعاب', Colors.tealAccent,
                            onTap: () {
                          if (!_can('canManageActivities')) {
                            _showNoPerm();
                            return;
                          }
                          Navigator.pop(context);
                          _showGamesSelector();
                        }),
                        _buildGridItem(Icons.ondemand_video, 'Royal Watch',
                            const Color(0xFFEC4899),
                            onTap: _onRoyalWatchTap),
                        _buildGridItem(
                            isBattle ? Icons.flash_off : Icons.flash_on,
                            isBattle ? 'إنهاء المعركة' : 'معركة الفريق',
                            isBattle ? Colors.red : Colors.blue, onTap: () {
                          if (!_can('canManageBattle')) {
                            _showNoPerm();
                            return;
                          }
                          Navigator.pop(context);
                          if (isBattle) {
                            widget.onEndBattle();
                          } else {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (context) =>
                                  BattleSetupSheet(roomId: widget.roomId),
                            );
                          }
                        }),
                        if (widget.hasPower)
                          _buildGridItem(
                              _roomPassword != null
                                  ? Icons.lock
                                  : Icons.lock_open,
                              _roomPassword != null
                                  ? 'الغرفة مقفلة'
                                  : 'قفل الغرفة',
                              Colors.amber, onTap: () {
                            if (!_can('canLockRoom')) {
                              _showNoPerm();
                              return;
                            }
                            Navigator.pop(context);
                            _showLockRoomDialog();
                          }),
                        _buildGridItem(Icons.brush, 'موضوع', Colors.brown,
                            onTap: () {
                          Navigator.pop(context);
                          RoomThemeShopSheet.show(context, widget.roomId);
                        }),
                        _buildGridItem(
                            Icons.bar_chart, 'إحصائيات', Colors.purple,
                            onTap: () {
                          Navigator.pop(context);
                          _showRoomStatistics();
                        }),
                        _buildGridItem(
                            Icons.leaderboard, 'تصنيف', Colors.indigo,
                            onTap: () {
                          Navigator.pop(context);
                          _showRoomUserRanking();
                        }),
                        _buildGridItem(
                            Icons.sports_mma, 'سجل المعارك', Colors.deepOrange,
                            onTap: () {
                          Navigator.pop(context);
                          _showBattleLeaderboard();
                        }),
                        if (widget.hasPower)
                          _buildGridItem(
                              Icons.notifications, 'إشعارات', Colors.teal,
                              onTap: () {
                          Navigator.pop(context);
                          _showCustomNotifications();
                        }),
                        if (widget.hasPower)
                          _buildGridItem(
                              Icons.settings, 'الإعدادات', Colors.purple,
                              onTap: () {
                            Navigator.pop(context);
                            _showSettingsMenu();
                          }),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _sectionHeader('أخرى'),
                    const SizedBox(height: 15),
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 20,
                      crossAxisSpacing: 10,
                      children: [
                        _buildGridItem(
                            Icons.emoji_events, 'متصدر الدعم', Colors.amber,
                            onTap: () {
                          Navigator.pop(context);
                          if (widget.onShowLeaderboard != null) {
                            widget.onShowLeaderboard!();
                          }
                        }),
                        _buildGridItem(
                            Icons.campaign, 'استدعاء الأعضاء', Colors.orange,
                            onTap: () {
                          if (widget.hasPower) {
                            _callMembers();
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'عذراً، هذا الخيار للمشرفين فقط 👑')));
                          }
                        }),
                        _buildGridItem(
                            Icons.thumb_up, 'توصية للأصدقاء', Colors.pink,
                            onTap: _shareRoom),
                        _buildGridItem(
                            Icons.shopping_cart, 'المتجر', Colors.blue,
                            onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const StorePage()));
                        }),
                        _buildGridItem(Icons.report_problem_outlined, 'إبلاغ',
                            Colors.orange, onTap: () {
                          Navigator.pop(context);
                          _showReportSheet();
                        }),
                      ],
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showNoPerm() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('عذراً، لا تملك صلاحية الوصول لهذا الخيار 👑')));
  }

  Widget _buildGridItem(IconData icon, String label, Color color,
      {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.3))),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Flexible(
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 10))),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 15),
        decoration: BoxDecoration(
          color: const Color(0xFF1A3B4F).withValues(alpha: 0.8),
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(5), bottomLeft: Radius.circular(5)),
        ),
        child: Text(title,
            style: const TextStyle(
                color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
            textAlign: TextAlign.right),
      );

  Widget _quickActionItem(IconData icon, String label, Color color,
          {bool hasSwitch = false,
          bool switchVal = false,
          Function(bool)? onChanged,
          VoidCallback? onTap}) =>
      GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
                alignment: Alignment.bottomCenter,
                clipBehavior: Clip.none,
                children: [
                  Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: color.withValues(alpha: 0.5), width: 1)),
                      child: Icon(icon, color: color, size: 28)),
                  if (hasSwitch)
                    Positioned(
                        bottom: -15,
                        child: Transform.scale(
                            scale: 0.6,
                            child: Switch(
                                value: switchVal,
                                onChanged: onChanged,
                                activeThumbColor: Colors.green))),
                ]),
            const SizedBox(height: 15),
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
                textAlign: TextAlign.center),
          ],
        ),
      );
}
