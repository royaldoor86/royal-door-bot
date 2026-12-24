import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../models/user_model.dart';
import '../models/rewards_models.dart';
import '../services/rewards_service.dart';

import '../constants/rewards_constants.dart';
import 'rewards_inbox_page.dart';
import '../services/notifications_service.dart';
import '../services/user_settings_service.dart';
import 'package:audioplayers/audioplayers.dart';
import '../widgets/feature_lock_wrapper.dart';
import 'support_center_page.dart';
import '../widgets/purchase_feedback.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class RewardsPage extends StatefulWidget {
  const RewardsPage({super.key});

  @override
  State<RewardsPage> createState() => _RewardsPageState();
}

class _RewardsPageState extends State<RewardsPage>
    with TickerProviderStateMixin {
  late AnimationController _rotationController;
  late AnimationController _pulseController;
  late AnimationController _waveController;
  late AnimationController _coinRiseController;
  late AnimationController _coinBurstController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final RewardsService _rewardsService = RewardsService();
  final GlobalKey _walletKey = GlobalKey();
  final GlobalKey _royalOrbKey = GlobalKey();
  bool _isProcessing = false;
  late AudioPlayer _audioPlayer;
  Timer? _countdownTimer;
  bool _isCoinAnimating = false;
  bool _isCoinBurstAnimating = false;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      duration: const Duration(seconds: 20),
      vsync: this,
    );
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _waveController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    );
    _coinRiseController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _coinBurstController = AnimationController(
      duration: const Duration(milliseconds: 1700),
      vsync: this,
    );
    _rotationController.repeat();
    _pulseController.repeat(reverse: true);
    _waveController.repeat();
    _audioPlayer = AudioPlayer();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _runRewardsLifecycle();
  }

  Future<void> _runRewardsLifecycle() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await RewardsService().cleanupExpiredRewards();
      await _rewardsService.processDueDailyRewardsForUser(
        user.uid,
        isManualActivation: false,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _pulseController.dispose();
    _waveController.dispose();
    _coinRiseController.dispose();
    _coinBurstController.dispose();
    _audioPlayer.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _playSound() async {
    try {
      if (UserSettingsService.soundEffectsEnabled) {
        await _audioPlayer.play(AssetSource('sounds/coin_sound.mp3'));
      }
    } catch (e) {
      debugPrint('Error playing sound: $e');
    }
  }

  String _formatNumber(num number) {
    return NumberFormat.decimalPattern('ar').format(number);
  }

  String _gemsToDinar(num gems) {
    final dinar = (gems / 500) * 1500;
    return '${_formatNumber(dinar)} د.ع';
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: FeatureLockWrapper(
        lockField: 'isLoyaltyLocked',
        child: StableStreamBuilder<DocumentSnapshot>(
          stream: user != null
              ? _db.collection('users').doc(user.uid).snapshots()
              : null,
          builder: (context, userSnapshot) {
            if (!userSnapshot.hasData) {
              return const Scaffold(
                backgroundColor: Color(0xFF0F2027),
                body: Center(
                  child: CircularProgressIndicator(color: Colors.amberAccent),
                ),
              );
            }

            final userData = UserModel.fromMap(
              userSnapshot.data!.data() as Map<String, dynamic>,
              userSnapshot.data!.id,
            );

            return FutureBuilder<Map<String, dynamic>>(
              future: _rewardsService.getRewardsSettings(),
              builder: (context, settingsSnapshot) {
                final isMaintenance = settingsSnapshot
                        .data?[RewardsConstants.configIsMaintenance] ??
                    false;

                return Scaffold(
                  body: Stack(
                    children: [
                      // Premium Background
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF071A2B),
                              Color(0xFF0D3040),
                              Color(0xFF164B55),
                              Color(0xFF081827),
                            ],
                          ),
                        ),
                      ),

                      _buildStarField(),

                      if (_isCoinBurstAnimating) _buildCoinBurstOverlay(),

                      SafeArea(
                        child: StableStreamBuilder<List<ActiveReward>>(
                          stream: _rewardsService.getActiveRewards(
                            userData.uid,
                          ),
                          builder: (context, rewardsSnapshot) {
                            final allRewards = rewardsSnapshot.data ?? [];
                            final activeRewards = allRewards
                                .where((reward) => reward.isActive)
                                .where((reward) =>
                                    !DateTime.now().isAfter(reward.endTime))
                                .toList();
                            final activePackagesCount = activeRewards.length;
                            double dailyGems = activeRewards.fold(
                              0,
                              (prev, item) => prev + item.dailyReward,
                            );

                            return Column(
                              children: [
                                // 1. TOP NAVIGATION (Advantages, Market, Stats)
                                _buildTopNav(context),

                                if (isMaintenance)
                                  Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 10,
                                    ),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.red.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        10,
                                      ),
                                      border: Border.all(
                                        color: Colors.red.withValues(
                                          alpha: 0.5,
                                        ),
                                      ),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(
                                          Icons.warning,
                                          color: Colors.redAccent,
                                          size: 20,
                                        ),
                                        SizedBox(width: 10),
                                        Text(
                                          "النظام في وضع الصيانة حالياً. بعض الميزات معطلة.",
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                Expanded(
                                  child: SingleChildScrollView(
                                    physics: const BouncingScrollPhysics(),
                                    child: Column(
                                      children: [
                                        const SizedBox(height: 10),
                                        const SizedBox(height: 30),

                                        // 3. WALLET BALANCES
                                        _buildWalletSection(
                                            userData, activePackagesCount),
                                        const SizedBox(height: 40),

                                        // 4. CENTRAL ROYAL ORB
                                        _buildRoyalOrb(
                                          dailyGems,
                                          activePackagesCount,
                                        ),
                                        const SizedBox(height: 30),

                                        // 4.5 NEXT GIFT COUNTDOWN
                                        _buildNextGiftCountdown(activeRewards),
                                        const SizedBox(height: 20),

                                        // 5. ORB ACTIONS (Activation & Packages)
                                        _buildOrbActions(
                                          userData.uid,
                                          isMaintenance,
                                          userData,
                                          activeRewards,
                                        ),
                                        const SizedBox(height: 30),

                                        // 6. SMART NOTIFICATIONS
                                        _buildSmartNotificationsCard(
                                          userData.uid,
                                        ),
                                        const SizedBox(height: 20),

                                        // 7. HELP CENTER
                                        _buildHelpCenterCard(),
                                        const SizedBox(height: 60),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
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

  Widget _buildNextGiftCountdown(List<ActiveReward> activeRewards) {
    final now = DateTime.now();
    DateTime? nextClaimAt;
    var readyNow = false;

    for (final reward in activeRewards) {
      if (!reward.isActive || now.isAfter(reward.endTime)) continue;
      if (reward.lastRewardDate == null) {
        readyNow = true;
        break;
      }
      final candidate =
          reward.lastRewardDate!.add(const Duration(hours: 24));
      if (!candidate.isAfter(now)) {
        readyNow = true;
        break;
      }
      if (nextClaimAt == null || candidate.isBefore(nextClaimAt)) {
        nextClaimAt = candidate;
      }
    }

    if (!readyNow && nextClaimAt == null) {
      return const SizedBox.shrink();
    }

    final remaining = readyNow
        ? Duration.zero
        : nextClaimAt!.difference(now);
    final progress = readyNow
        ? 1.0
        : (1 - remaining.inSeconds / const Duration(hours: 24).inSeconds)
            .clamp(0.0, 1.0);
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: readyNow
              ? Colors.greenAccent.withValues(alpha: 0.4)
              : Colors.white10,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: (readyNow ? Colors.greenAccent : Colors.amberAccent)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  readyNow ? Icons.card_giftcard_rounded : Icons.hourglass_top_rounded,
                  color: readyNow ? Colors.greenAccent : Colors.amberAccent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'الهدية التالية',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        fontFamily: 'Orbitron',
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      readyNow
                          ? 'جاهزة للاستلام الآن'
                          : 'متبقي $hours ساعة و $minutes دقيقة',
                      style: TextStyle(
                        color: readyNow
                            ? Colors.greenAccent
                            : Colors.white54,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${(progress * 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  color: readyNow ? Colors.greenAccent : Colors.amberAccent,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Orbitron',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(
                readyNow ? Colors.greenAccent : Colors.amberAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpCenterCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.lightbulb_outline,
              color: Colors.amber,
              size: 24,
            ),
          ),
          const SizedBox(width: 15),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "مركز المساعدة",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    fontFamily: 'Orbitron',
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  "تعرف على كيفية زيادة هدايا الولاء الملكية",
                  style: TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _showInstructionsDialog(context),
            icon: const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white24,
              size: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartNotificationsCard(String uid) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orangeAccent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.notifications_active,
              color: Colors.orangeAccent,
              size: 24,
            ),
          ),
          const SizedBox(width: 15),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "تنبيهات ذكية",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    fontFamily: 'Orbitron',
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  "تفعيل تنبيهات قبل وقت هدايا الولاء الملكية",
                  style: TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _showSmartNotificationsDialog(uid),
            icon: const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white24,
              size: 16,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showSmartNotificationsDialog(String uid) async {
    final isScheduled =
        await NotificationsService.isHarvestReminderScheduled();
    DateTime? nextAt;
    try {
      final settingsDoc = await _db
          .collection('users')
          .doc(uid)
          .collection('settings')
          .doc('rewards_notifications')
          .get();
      final settings = settingsDoc.data();
      if (settings?['smartNotificationsEnabled'] == true) {
        nextAt =
            (settings?['nextNotificationAt'] as Timestamp?)?.toDate();
      }
    } catch (_) {}
    if (!mounted) return;

    final enabled = isScheduled;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF0F2027),
        title: const Text(
          'تنبيهات ذكية 🔔',
          style: TextStyle(
            color: Colors.orangeAccent,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  enabled
                      ? Icons.notifications_active
                      : Icons.notifications_off_outlined,
                  color: enabled ? Colors.greenAccent : Colors.white38,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  enabled ? 'التنبيهات مفعّلة' : 'التنبيهات غير مفعّلة',
                  style: TextStyle(
                    color: enabled ? Colors.greenAccent : Colors.white70,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (enabled && nextAt != null) ...[
              const SizedBox(height: 8),
              Text(
                'موعد التنبيه القادم: ${_formatDateTime(nextAt)}',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 14),
            const Text(
              'سيصلك إشعار على جهازك عند جاهزية هدية الولاء بعد 24 ساعة من آخر استلام.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            const Text(
              'الميزات:',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            _notificationFeature(
              'إشعار عند جاهزية هدية الولاء بعد 24 ساعة',
              Icons.timer,
            ),
            _notificationFeature(
                'حفظ تفضيل التنبيهات لحسابك', Icons.cloud_done),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق', style: TextStyle(color: Colors.white24)),
          ),
          if (enabled)
            ElevatedButton(
              onPressed: () => _disableSmartNotifications(uid, dialogContext),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.withValues(alpha: 0.8),
              ),
              child: const Text(
                'إيقاف',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          else
            ElevatedButton(
              onPressed: () => _enableSmartNotifications(uid, dialogContext),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orangeAccent,
              ),
              child: const Text(
                'تفعيل الآن',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _enableSmartNotifications(
      String uid, BuildContext dialogContext) async {
    try {
      var nextNotificationAt = DateTime.now().add(const Duration(hours: 24));
      final activeRewards = await _db
          .collection('users')
          .doc(uid)
          .collection(RewardsConstants.collectionActiveRewards)
          .where('status', isEqualTo: 'active')
          .get();

      for (final doc in activeRewards.docs) {
        final lastRewardDate =
            (doc.data()['lastRewardDate'] as Timestamp?)?.toDate();
        if (lastRewardDate != null) {
          final candidate = lastRewardDate.add(const Duration(hours: 24));
          if (candidate.isAfter(DateTime.now()) &&
              candidate.isBefore(nextNotificationAt)) {
            nextNotificationAt = candidate;
          }
        }
      }

      final scheduled = await NotificationsService.scheduleHarvestReminder(
        scheduledAt: nextNotificationAt,
      );
      if (!scheduled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'تعذر جدولة التنبيه — تأكد من السماح بالإشعارات من إعدادات الجهاز'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      await _db
          .collection('users')
          .doc(uid)
          .collection('settings')
          .doc('rewards_notifications')
          .set({
        'smartNotificationsEnabled': true,
        'nextNotificationAt': Timestamp.fromDate(nextNotificationAt),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      if (dialogContext.mounted) Navigator.pop(dialogContext);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'تم تفعيل التنبيهات وجدولتها — موعدها: ${_formatDateTime(nextNotificationAt)}'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر تفعيل التنبيهات: $error'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _disableSmartNotifications(
      String uid, BuildContext dialogContext) async {
    try {
      await NotificationsService.cancelHarvestReminder();
      await _db
          .collection('users')
          .doc(uid)
          .collection('settings')
          .doc('rewards_notifications')
          .set({
        'smartNotificationsEnabled': false,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      if (dialogContext.mounted) Navigator.pop(dialogContext);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إيقاف تنبيهات هدايا الولاء'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر إيقاف التنبيهات: $error'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Widget _notificationFeature(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: Colors.orangeAccent, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopNav(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _navActionIcon(
                    Icons.mail_outline_rounded,
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const RewardsInboxPage(),
                      ),
                    ),
                    size: 22,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 5),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            "مكافآت الولاء الملكية",
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
              fontFamily: 'Orbitron',
            ),
          ),
          const SizedBox(width: 10),
          _navActionIcon(
            Icons.arrow_forward_ios,
            () => Navigator.pop(context),
            size: 18,
            color: Colors.white,
          ),
          _navActionIcon(
            Icons.info_outline,
            _showRoyalRewardsNotice,
            size: 19,
            color: Colors.white70,
          ),
        ],
      ),
    );
  }

  Widget _navActionIcon(
    IconData icon,
    VoidCallback onTap, {
    double size = 20,
    Color color = Colors.white70,
  }) {
    return IconButton(
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(),
      icon: Icon(icon, color: color, size: size),
      onPressed: onTap,
    );
  }

  void _showRoyalRewardsNotice() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تنبيه مكافآت الولاء الملكية'),
        content: const Text(
          'النقاط والعملات وهدايا الولاء الملكية مجانية وافتراضية داخل التطبيق فقط. يحصل المستخدم عليها من نشاطه داخل التطبيق، مثل تسجيل الدخول وتوثيق البريد الإلكتروني ورقم الهاتف، ويمكن استخدامها لاستلام هدايا وموضوعات داخل التطبيق فقط. لا تملك أي قيمة نقدية خارج التطبيق، ولا يمكن سحبها أو استبدالها بأموال. التطبيق لا يستهدف الأطفال دون سن 13 عاماً.',
          textAlign: TextAlign.right,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('فهمت'),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletSection(UserModel userData, int activePackagesCount) {
    return Container(
      key: _walletKey,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF1E3A8A).withValues(alpha: 0.7),
            const Color(0xFF3B82F6).withValues(alpha: 0.5),
            const Color(0xFF1E40AF).withValues(alpha: 0.7),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.15), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(alpha: 0.2),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          // Gems - Prominent
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.diamond,
                          color: Colors.amber, size: 16),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      "الجواهر",
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _formatNumber(userData.loyaltyGems.toDouble()),
                  style: const TextStyle(
                    color: Colors.amber,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Orbitron',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Dinar Value & Active Packages
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2_outlined,
                        color: Colors.white70, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      "$activePackagesCount باقة",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              // الدينار العراقي
              Text(
                '${_formatNumber(userData.loyaltyDinarBalance)} د.ع',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoyalOrb(double dailyGems, int activePackagesCount) {
    return Center(
      key: _royalOrbKey,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, child) {
          return SizedBox(
            width: 320,
            height: 320,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // الحلقة الخارجية المقسمة من المرجع
                _buildGlowingRing(300),
                // حلقة الدائرة الوسطى الشفافة
                _buildShadowCircle(226, 0, 0.10, false),
                // خمس كوينزات موزعة حول الدائرة الوسطى
                _buildRotatingCoins(false),
                // الدائرة الداخلية الزرقاء
                _buildWaterCircle(168, dailyGems, activePackagesCount),
              ],
            ),
          );
        },
      ),
    );
  }

  // الدائرة مع الظلال الغامقة
  Widget _buildShadowCircle(
      double size, double progress, double baseAlpha, bool isWaiting) {
    final shadowIntensity = baseAlpha + (progress * 0.3);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withValues(alpha: shadowIntensity),
        border: Border.all(
          color: (isWaiting ? Colors.orange : Colors.purple)
              .withValues(alpha: 0.4),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isWaiting ? Colors.orange : Colors.purple)
                .withValues(alpha: 0.3),
            blurRadius: 25,
            spreadRadius: 8,
          ),
        ],
      ),
    );
  }

  // الحلقة المضيئة الخارجية المقسمة
  Widget _buildGlowingRing(double size) {
    return AnimatedBuilder(
      animation: Listenable.merge([_pulseController, _rotationController]),
      builder: (context, child) {
        final pulseScale = 1 + (_pulseController.value * 0.018);
        return Transform.scale(
          scale: pulseScale,
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: SegmentedRoyalRingPainter(
                pulse: _pulseController.value,
                rotation: _rotationController.value,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWaterCircle(
    double size,
    double dailyGems,
    int activePackagesCount,
  ) {
    const fillProgress = 0.55;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.blue.withValues(alpha: 0.82),
            Colors.cyan.withValues(alpha: 0.66),
            Colors.purple.withValues(alpha: 0.54),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.3),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(alpha: 0.4),
            blurRadius: 20,
            spreadRadius: 8,
          ),
        ],
      ),
      child: ClipOval(
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: _waveController,
              builder: (context, child) => CustomPaint(
                painter: WaterWavePainter(
                  animationValue: _waveController.value,
                  progress: fillProgress,
                  color: Colors.white.withValues(alpha: 0.3),
                ),
                size: Size(size, size),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "إجمالي الهدايا اليومية",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${_formatNumber(dailyGems)} د.ع',
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'Orbitron',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$activePackagesCount باقات نشطة',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // خمس عملات ذهبية تدور حول الدائرة الوسطى
  Widget _buildRotatingCoins(bool isWaiting) {
    return SizedBox(
      width: 320,
      height: 320,
      child: AnimatedBuilder(
        animation: Listenable.merge([_rotationController, _coinRiseController]),
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: List.generate(5, (index) {
              final orbitAngle = (_rotationController.value * 2 * math.pi) +
                  (index * 2 * math.pi / 5);
              const orbitRadius = 112.0;
              final baseX = math.cos(orbitAngle) * orbitRadius;
              final baseY = math.sin(orbitAngle) * orbitRadius;

              if (_isCoinAnimating) {
                final progress = _coinRiseController.value;
                final gatherX = baseX * (1 - progress);
                final gatherY = baseY * (1 - progress);
                final lift = -70 * progress;
                final scale = 1 + (0.42 * progress);
                return Transform.translate(
                  offset: Offset(gatherX, gatherY + lift),
                  child: Transform.scale(
                    scale: scale,
                    child: Transform.rotate(
                      angle: progress * math.pi * 3,
                      child: Opacity(
                        opacity: (1 - progress * 0.15).clamp(0.0, 1.0),
                        child: _buildGoldCoin(),
                      ),
                    ),
                  ),
                );
              }

              return Transform.translate(
                offset: Offset(baseX, baseY),
                child: Transform.rotate(
                  angle: orbitAngle + math.pi / 2,
                  child: _buildGoldCoin(),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  // عملة ذهبية مفصلة
  Widget _buildGoldCoin() {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            Colors.amber.shade50,
            Colors.amber.shade200,
            Colors.amber.shade400,
            Colors.orange.shade700,
          ],
          stops: const [0.0, 0.25, 0.65, 1.0],
        ),
        border: Border.all(color: Colors.amber.shade700, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withValues(alpha: 0.55),
            blurRadius: 7,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.amber.shade800, width: 0.8),
          ),
          child: Center(
            child: Text(
              'د',
              style: TextStyle(
                color: Colors.amber.shade900,
                fontSize: 7,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrbActions(
    String uid,
    bool isMaintenance,
    UserModel userData,
    List<ActiveReward> activeRewards,
  ) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final now = DateTime.now();
        final readyRewards = activeRewards.where((reward) {
          if (!reward.isActive || now.isAfter(reward.endTime)) return false;
          if (reward.lastRewardDate == null) return true;
          return !now
              .isBefore(reward.lastRewardDate!.add(const Duration(hours: 24)));
        }).toList();
        final hasActiveRewards = activeRewards.any(
          (reward) => reward.isActive && !now.isAfter(reward.endTime),
        );
        final ownedPackageIds = activeRewards
            .where((reward) => reward.isActive && !now.isAfter(reward.endTime))
            .map((reward) =>
                reward.metadata?['loyaltyPackageId']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();
        final canActivate =
            readyRewards.isNotEmpty && !isMaintenance && !_isProcessing;

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _actionButton(
              icon: _isProcessing
                  ? Icons.sync
                  : (canActivate ? Icons.bolt : Icons.timer_outlined),
              label: _isProcessing
                  ? 'جاري...'
                  : canActivate
                      ? 'استلام الهدية'
                      : hasActiveRewards
                          ? 'انتظار الاستلام'
                          : 'لا توجد باقة',
              color:
                  canActivate ? Colors.deepPurpleAccent : Colors.orangeAccent,
              onTap: !canActivate ? null : () => _onActivate(uid),
              isPulse: canActivate,
            ),
            const SizedBox(width: 18),
            _actionButton(
              icon: Icons.shopping_bag_rounded,
              label: 'المفعلة',
              color: Colors.amber,
              onTap: () => _showActivePackagesDialog(userData),
            ),
            const SizedBox(width: 18),
            _actionButton(
              icon: Icons.storefront_rounded,
              label: 'المتجر',
              color: Colors.cyanAccent,
              onTap: () =>
                  _showPackageStoreDialog(userData, ownedPackageIds),
            ),
          ],
        );
      },
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
    bool isPulse = false,
  }) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) => Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.1),
                border: Border.all(
                  color: color.withValues(alpha: 0.4),
                  width: 2,
                ),
                boxShadow: [
                  if (isPulse)
                    BoxShadow(
                      color: color.withValues(
                        alpha: 0.3 * _pulseController.value,
                      ),
                      blurRadius: 15,
                      spreadRadius: 2,
                    ),
                ],
              ),
              child: Icon(icon, color: color, size: 30),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildStarField() {
    return Stack(
      children: List.generate(15, (i) {
        final r = math.Random(i);
        return AnimatedBuilder(
          animation: _rotationController,
          builder: (context, child) => Positioned(
            left: r.nextDouble() * MediaQuery.of(context).size.width,
            top: (r.nextDouble() * MediaQuery.of(context).size.height +
                    (_rotationController.value * 50)) %
                MediaQuery.of(context).size.height,
            child: Container(
              width: 2,
              height: 2,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      }),
    );
  }

  // --- Actions & Helpers ---

  void _onActivate(String uid) {
    HapticFeedback.mediumImpact();
    _playSound();
    _activateDailyReward(uid);
  }

  Future<void> _triggerCoinBurst() async {
    if (!mounted) return;
    setState(() => _isCoinBurstAnimating = true);
    await _coinBurstController.forward(from: 0);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (mounted) {
      setState(() => _isCoinBurstAnimating = false);
    }
  }

  Future<void> _activateDailyReward(String uid) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    // التحقق من وجود باقات نشطة
    final activeRewards = await _db
        .collection('users')
        .doc(uid)
        .collection('active_rewards')
        .get();

    if (activeRewards.docs.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تحتاج إلى باقة نشطة لتفعيل العداد'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      setState(() => _isProcessing = false);
      return;
    }

    // التحقق من حالة الحظر
    final userDoc = await _db.collection('users').doc(uid).get();
    if (userDoc.exists && (userDoc.data()?['isBanned'] ?? false)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('حسابك محظور حالياً. لا يمكنك استخدام هذه الميزة.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      setState(() => _isProcessing = false);
      return;
    }

    try {
      setState(() {
        _isCoinAnimating = true;
      });
      _coinRiseController.forward(from: 0);
      await Future.delayed(const Duration(milliseconds: 650));

      final totalLoyaltyReward =
          await _rewardsService.processDueDailyRewardsForUser(
        uid,
        isManualActivation: true,
      );

      setState(() {
        _isCoinAnimating = false;
      });
      _coinRiseController.reset();

      await _triggerCoinBurst();

      if (totalLoyaltyReward > 0) {
        _showSuccessAnimation(totalLoyaltyReward);
        NotificationsService.scheduleHarvestReminder();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تمت معالجة مكافأة الولاء بنجاح'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        showPurchaseError(context, e, fallback: 'حدث خطأ');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showActivePackagesDialog(UserModel userData) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => LayoutBuilder(
        builder: (context, constraints) {
          final screen = MediaQuery.sizeOf(context);
          final safeBottom = MediaQuery.paddingOf(context).bottom;
          final sheetHeight =
              (screen.height * 0.92).clamp(420.0, screen.height - 24);
          return Container(
            height: sheetHeight,
            padding: EdgeInsets.fromLTRB(12, 10, 12, 18 + safeBottom),
            decoration: const BoxDecoration(
              color: Color(0xFF0F2027),
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _db
                  .collection('users')
                  .doc(uid)
                  .collection('active_rewards')
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.amber),
                  );
                }
                final activeRewards = snapshot.data!.docs;
                if (activeRewards.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined,
                            size: 60, color: Colors.white24),
                        SizedBox(height: 16),
                        Text(
                          'لا توجد باقات نشطة حالياً',
                          style: TextStyle(color: Colors.white60, fontSize: 16),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: activeRewards.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final reward =
                        activeRewards[index].data();
                    return _buildActivePackageCard(reward);
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildActivePackageCard(Map<String, dynamic> reward) {
    final name = reward['packageName']?.toString() ?? 'باقة غير معروفة';
    final total = (reward['totalReward'] as num?)?.toDouble() ?? 0;
    final daily = (reward['dailyReward'] as num?)?.toDouble() ?? 0;
    final start = (reward['startTime'] as Timestamp?)?.toDate() ??
        (reward['activatedAt'] as Timestamp?)?.toDate() ??
        DateTime.now();
    final end = (reward['endTime'] as Timestamp?)?.toDate() ??
        start.add(const Duration(days: 30));
    final now = DateTime.now();
    final maxClaimsValue = (reward['maxClaims'] as num?)?.toInt() ?? 30;
    final maxClaims = maxClaimsValue > 0 ? maxClaimsValue : 30;
    final claimed =
        ((reward['claimedDays'] as num?)?.toInt() ?? 0).clamp(0, maxClaims);
    final remainingClaims = maxClaims - claimed;
    final progress = claimed / maxClaims;
    final daysLeft =
        end.difference(now).isNegative ? 0 : end.difference(now).inDays;
    final lastClaim = (reward['lastRewardDate'] as Timestamp?)?.toDate();
    final nextClaim = lastClaim?.add(const Duration(hours: 24));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.amber.withValues(alpha: 0.15),
            Colors.orange.withValues(alpha: 0.07),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.workspace_premium,
                    color: Colors.amber, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('$daysLeft يوم',
                    style: const TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                  child: _buildDetailItem(
                      'المجموع', '${_formatNumber(total)} د.ع', Colors.amber)),
              const SizedBox(width: 8),
              Expanded(
                  child: _buildDetailItem('الهدية اليومية',
                      '${_formatNumber(daily)} د.ع', Colors.cyanAccent)),
              const SizedBox(width: 8),
              Expanded(
                  child: _buildDetailItem('الاستلامات', '$claimed / $maxClaims',
                      Colors.greenAccent)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.white10,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
              minHeight: 7,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'تم استلام $claimed من $maxClaims • متبقٍ $remainingClaims',
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
          const SizedBox(height: 6),
          Text(
            nextClaim == null
                ? 'الهدية التالية: جاهزة الآن'
                : now.isBefore(nextClaim)
                    ? 'الهدية التالية: ${_formatDateTime(nextClaim)}'
                    : 'الهدية التالية: جاهزة الآن',
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
          if (lastClaim != null) ...[
            const SizedBox(height: 3),
            Text('آخر استلام: ${_formatDateTime(lastClaim)}',
                style: const TextStyle(color: Colors.white38, fontSize: 9)),
          ],
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    return '${date.year}/${date.month}/${date.day} $h:$m';
  }

  Widget _buildDetailItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 9),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            fontFamily: 'Orbitron',
          ),
        ),
      ],
    );
  }

  void _showPackageStoreDialog(
      UserModel userData, Set<String> ownedPackageIds) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => LayoutBuilder(
        builder: (context, constraints) {
          final screen = MediaQuery.sizeOf(context);
          final safeBottom = MediaQuery.paddingOf(context).bottom;
          final sheetHeight =
              (screen.height * 0.92).clamp(420.0, screen.height - 24);
          return Container(
            height: sheetHeight,
            padding: EdgeInsets.fromLTRB(12, 10, 12, 18 + safeBottom),
            decoration: const BoxDecoration(
              color: Color(0xFF0F2027),
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _db
                  .collection('loyalty_packages')
                  .where('isActive', isEqualTo: true)
                  .orderBy('sortOrder')
                  .snapshots(),
              builder: (context, snapshot) {
                final docs = snapshot.data?.docs ?? [];
                return Column(
                  children: [
                    Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(8))),
                    const SizedBox(height: 18),
                    const Text('مركز مكافآت الولاء الملكية',
                        style: TextStyle(
                            color: Colors.amber,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'Orbitron')),
                    const SizedBox(height: 16),
                    Expanded(
                      child: docs.isEmpty
                          ? const Center(
                              child: Text('لا توجد باقات ولاء متاحة حالياً',
                                  style: TextStyle(color: Colors.white54)))
                          : LayoutBuilder(
                              builder: (context, gridConstraints) {
                                final width = gridConstraints.maxWidth;
                                final columns = width >= 650
                                    ? 3
                                    : width >= 330
                                        ? 2
                                        : 1;
                                final cardAspect = columns == 1
                                    ? 1.18
                                    : columns == 2
                                        ? 0.70
                                        : 0.68;
                                return GridView.builder(
                                  padding: EdgeInsets.fromLTRB(
                                    2,
                                    2,
                                    2,
                                    28 + safeBottom,
                                  ),
                                  physics: const BouncingScrollPhysics(),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: 10,
                                    mainAxisSpacing: 12,
                                    childAspectRatio: cardAspect,
                                  ),
                                  itemCount: docs.length,
                                  itemBuilder: (context, index) {
                                    final data = docs[index].data();
                                    return _buildPackageCard({
                                      'packageId': docs[index].id,
                                      'name': data['name'] ?? 'باقة ولاء',
                                      'priceDinar': data['priceDinar'] ?? 0,
                                      'cost':
                                          data['gems'] ?? data['points'] ?? 0,
                                      'total': data['totalReward'] ??
                                          data['stars'] ??
                                          0,
                                      'daily': data['dailyReward'] ?? 0,
                                      'percentage': data['percentage'] ?? 0,
                                      'duration': 30,
                                      'contentType':
                                          data['contentType'] ?? 'text',
                                      'text': data['text'],
                                      'imageUrl': data['imageUrl'],
                                      'color': _packageColor(data['color']),
                                      'icon': Icons.workspace_premium,
                                    }, userData,
                                        ownedPackageIds.contains(docs[index].id));
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildPackageCard(Map<String, dynamic> plan, UserModel userData,
      bool isOwned) {
    final color = plan['color'] as Color;
    final cost = (plan['cost'] as num).toDouble();
    final daily = (plan['daily'] as num).toDouble();
    final total = (plan['total'] as num).toDouble();
    final percentage = (plan['percentage'] as num).toDouble();
    final canAfford = userData.loyaltyGems >= cost;

    final imageUrl = plan['imageUrl'];
    final hasImage = plan['contentType'] == 'image' &&
        imageUrl is String &&
        imageUrl.isNotEmpty;

    return GestureDetector(
      onTap: () => _showPackageDetails(userData, plan, isOwned),
      child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF153D55),
            color.withValues(alpha: 0.22),
            const Color(0xFF081A2A),
          ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.48), width: 1),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasImage)
                    SmartNetworkImage(imageUrl, fit: BoxFit.cover)
                  else
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            color.withValues(alpha: 0.22),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Text(
                        plan['text']?.toString().trim().isNotEmpty == true
                            ? plan['text'].toString()
                            : 'باقة ولاء ملكية',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          height: 1.35,
                        ),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC071A2B)],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Text(
                      plan['name'].toString(),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _packageInfoRow(Icons.diamond, 'التفعيل',
                      '${_formatNumber(cost)} جوهرة • ${_gemsToDinar(cost)}'),
                  _packageInfoRow(Icons.auto_awesome, 'الهدية اليومية',
                      '${_formatNumber(daily)} د.ع'),
                  if (percentage > 0)
                    _packageInfoRow(Icons.percent, 'النسبة',
                        '${_formatNumber(percentage)}%'),
                  _packageInfoRow(Icons.account_balance_wallet, 'المجموع',
                      _formatNumber(total)),
                  _packageInfoRow(Icons.calendar_month, 'المدة', '30 يومًا'),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 34,
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isOwned
                          ? () => _showPackageDetails(userData, plan, true)
                          : (canAfford
                              ? () =>
                                  _showPackageDetails(userData, plan, false)
                              : null),
                      icon: Icon(
                          isOwned
                              ? Icons.check_circle_outline
                              : Icons.visibility_rounded,
                          size: 16),
                      label: Text(
                        isOwned
                            ? 'مفعلة'
                            : canAfford
                                ? 'عرض وتفعيل'
                                : 'رصيد غير كافٍ',
                        style: const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            isOwned ? Colors.white12 : (canAfford ? color : Colors.white12),
                        foregroundColor: isOwned
                            ? Colors.white54
                            : (canAfford ? Colors.black : Colors.white38),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _packageInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(icon, size: 12, color: Colors.amber),
          const SizedBox(width: 5),
          Text('$label: ',
              style: const TextStyle(color: Colors.white54, fontSize: 9)),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showPackageDetails(
      UserModel userData, Map<String, dynamic> plan, bool isOwned) async {
    final cost = (plan['cost'] as num).toDouble();
    final priceDinar = (plan['priceDinar'] as num?)?.toDouble() ?? 0;
    final remainingGems = userData.loyaltyGems - cost;
    final percentage = (plan['percentage'] as num).toDouble();
    final description = plan['text']?.toString().trim() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF0F2027),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(plan['name'].toString(),
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.amber, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    description,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ),
              _packageInfoRow(
                Icons.sell_outlined,
                'السعر',
                '${_formatNumber(priceDinar)} د.ع',
              ),
              _packageInfoRow(
                Icons.diamond,
                'تكلفة التفعيل',
                '${_formatNumber(cost)} جوهرة (${_gemsToDinar(cost)})',
              ),
              _packageInfoRow(
                Icons.account_balance_wallet_outlined,
                'رصيدك الحالي',
                '${_formatNumber(userData.loyaltyGems)} جوهرة',
              ),
              _packageInfoRow(
                Icons.account_balance_wallet,
                'الرصيد بعد التفعيل',
                '${_formatNumber(remainingGems)} جوهرة',
              ),
              _packageInfoRow(Icons.auto_awesome, 'الهدية اليومية',
                  '${_formatNumber(plan['daily'])} د.ع'),
              _packageInfoRow(Icons.account_balance_wallet, 'مجموع 30 يومًا',
                  '${_formatNumber(plan['total'])} د.ع'),
              if (percentage > 0)
                _packageInfoRow(Icons.percent, 'نسبة الباقة',
                    '${_formatNumber(percentage)}%'),
              _packageInfoRow(Icons.calendar_month, 'مدة الباقة', '30 يومًا'),
              _packageInfoRow(Icons.replay, 'عدد الاستلامات', '30 استلامًا'),
              if (isOwned)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'هذه الباقة مفعلة بالفعل ضمن باقاتك النشطة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(isOwned ? 'إغلاق' : 'رجوع')),
          if (!isOwned)
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: plan['color'] as Color),
              child: const Text('تأكيد التفعيل'),
            ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _activatePackage(userData, plan);
  }

  Future<void> _activatePackage(
      UserModel userData, Map<String, dynamic> plan) async {
    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: Colors.amberAccent),
      ),
    );

    try {
      final packageId = plan['packageId']?.toString();
      if (packageId == null || packageId.isEmpty) {
        throw StateError('معرف باقة الولاء غير موجود');
      }
      await _rewardsService.purchaseLoyaltyPackage(packageId);

      if (mounted) {
        Navigator.pop(context); // Dismiss loading
        _showSuccessPurchaseDialog(
          plan['name'].toString(),
          (plan['total'] as num).toDouble(),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Dismiss loading
        final alreadyActive = e.toString().contains('مفعلة بالفعل');
        if (alreadyActive) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('هذه الباقة مفعلة بالفعل ضمن باقاتك النشطة'),
              backgroundColor: Colors.orange,
            ),
          );
        } else {
          showPurchaseError(context, e, fallback: 'خطأ في تفعيل الهدية');
        }
      }
    }
  }

  void _showSuccessPurchaseDialog(String name, double total) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F2027),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.amber.withValues(alpha: 0.3)),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StableStreamBuilder<DocumentSnapshot>(
              stream: _db
                  .collection('users')
                  .doc(FirebaseAuth.instance.currentUser?.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const SizedBox.shrink();
                }
                final userData = UserModel.fromMap(
                  snapshot.data!.data() as Map<String, dynamic>,
                  snapshot.data!.id,
                );
                return CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.white10,
                  backgroundImage: userData.profilePic.isNotEmpty
                      ? NetworkImage(userData.profilePic)
                      : null,
                  child: userData.profilePic.isEmpty
                      ? const Icon(Icons.person,
                          size: 50, color: Colors.white24)
                      : null,
                );
              },
            ),
            const SizedBox(height: 15),
            const Text(
              'تهانينا! 👑',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                fontFamily: 'Orbitron',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'لقد قمت بتفعيل باقة $name بنجاح.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 5),
            Text(
              'إجمالي النجوم: ${_formatNumber(total)}',
              style: const TextStyle(
                color: Colors.amber,
                fontWeight: FontWeight.bold,
                fontFamily: 'Orbitron',
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber,
                foregroundColor: Colors.black,
              ),
              child: const Text('رائع'),
            ),
          ],
        ),
      ),
    );
  }

  void _showInstructionsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F2027),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => Container(
        padding: EdgeInsets.only(
          top: 20,
          left: 25,
          right: 25,
          bottom: MediaQuery.of(context).padding.bottom + 25,
        ),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const Text(
              "دليل مكافآت الولاء الملكية 👑",
              style: TextStyle(
                color: Colors.amber,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                fontFamily: 'Orbitron',
              ),
            ),
            const SizedBox(height: 15),
            const Text(
              "هنا يمكنك تفعيل عداد مكافآت الولاء الملكية كل 24 ساعة لاستلام نمو النجوم من الباقات النشطة بالمزايا الملكية.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 10),
            const Text(
              "تأكد من العودة يومياً لتفعيل مكافآت الولاء الملكية يدوياً لضمان عدم ضياع المكافأة اليومية.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 30),
            const Divider(color: Colors.white10),
            const SizedBox(height: 15),
            // ملاحظة تحويل وشحن الجواهر عبر الوكيل العام
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: Colors.amber.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: Colors.amberAccent, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'ملاحظة مهمة',
                        style: TextStyle(
                          color: Colors.amberAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _helpBullet(
                    'تحويل الجواهر: يمكنك تحويل جواهر الولاء إلى مستخدم آخر عبر الوكيل العام للتطبيق في وسائل الدعم، مع خصم عمولة 5% من قيمة الجواهر المحوّلة.',
                  ),
                  const SizedBox(height: 8),
                  _helpBullet(
                    'شحن مستخدم آخر: يمكنك شحن مستخدم آخر عبر الوكيل العام بإعطائه الآيدي الملكي للمستخدم المراد شحنه، وسيقوم الوكيل بتفعيل العداد له.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              "هل تحتاج إلى مساعدة إضافية؟",
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SupportCenterPage(),
                    ),
                  );
                },
                icon: const Icon(Icons.support_agent),
                label: const Text('فتح الدعم والمساعدة'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _helpBullet(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 5),
          child: Icon(Icons.circle, size: 6, color: Colors.amberAccent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.5),
          ),
        ),
      ],
    );
  }

  void _showSuccessAnimation(double reward) {
    HapticFeedback.heavyImpact();
    _playSound();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F2027),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StableStreamBuilder<DocumentSnapshot>(
              stream: _db
                  .collection('users')
                  .doc(FirebaseAuth.instance.currentUser?.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const SizedBox.shrink();
                }
                final userData = UserModel.fromMap(
                  snapshot.data!.data() as Map<String, dynamic>,
                  snapshot.data!.id,
                );
                return CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.white10,
                  backgroundImage: userData.profilePic.isNotEmpty
                      ? NetworkImage(userData.profilePic)
                      : null,
                  child: userData.profilePic.isEmpty
                      ? const Icon(Icons.person,
                          size: 50, color: Colors.white24)
                      : null,
                );
              },
            ),
            const SizedBox(height: 15),
            const Text(
              'تم استلام مكافآت الولاء الملكية بنجاح! 🎉',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontFamily: 'Orbitron',
              ),
            ),
            Text(
              '+${_formatNumber(reward)} د.ع دينار ولاء',
              style: const TextStyle(
                color: Colors.amber,
                fontFamily: 'Orbitron',
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('استمرار'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoinBurstOverlay() {
    final orbBox =
        _royalOrbKey.currentContext?.findRenderObject() as RenderBox?;
    final walletBox =
        _walletKey.currentContext?.findRenderObject() as RenderBox?;

    final start = orbBox == null
        ? Offset(MediaQuery.of(context).size.width / 2, 430)
        : orbBox.localToGlobal(orbBox.size.center(Offset.zero));
    final end = walletBox == null
        ? Offset(MediaQuery.of(context).size.width * 0.78, 160)
        : walletBox.localToGlobal(
            Offset(walletBox.size.width * 0.18, walletBox.size.height * 0.55));

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _coinBurstController,
        builder: (context, child) {
          final progress = _coinBurstController.value;
          return SizedBox.expand(
            child: Stack(
              children: List.generate(24, (index) {
                final random = math.Random(index * 97 + 31);
                final angle = random.nextDouble() * math.pi * 2;
                final scatter = 35 + random.nextDouble() * 125;
                final delay = (index % 6) * 0.025;
                final t = ((progress - delay) / (1 - delay)).clamp(0.0, 1.0);
                final dx = end.dx - start.dx;
                final dy = end.dy - start.dy;

                final spreadX =
                    math.cos(angle) * scatter * math.sin(t * math.pi);
                final spreadY =
                    math.sin(angle) * scatter * math.sin(t * math.pi);
                final arc = -100 * math.sin(t * math.pi);
                final left = start.dx - 14 + dx * t + spreadX;
                final top = start.dy - 14 + dy * t + spreadY + arc;
                final scale =
                    0.55 + (0.55 * math.sin(t * math.pi)) + (t * 0.15);

                return Positioned(
                  left: left,
                  top: top,
                  child: Transform.scale(
                    scale: scale,
                    child: Transform.rotate(
                      angle: t * math.pi * (3 + index % 3),
                      child: Opacity(
                        opacity: (1 - math.max(0.0, t - 0.82) * 5)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                        child: _buildGoldCoinSmall(),
                      ),
                    ),
                  ),
                );
              }),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGoldCoinSmall() {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF4A3), Color(0xFFFFC928), Color(0xFFE59A00)],
        ),
        border: Border.all(color: const Color(0xFFFFE082), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0x99FFC400), blurRadius: 10, spreadRadius: 1),
        ],
      ),
      child: const Center(
        child: Icon(Icons.diamond_rounded, size: 13, color: Color(0xFF8A5A00)),
      ),
    );
  }

  Color _packageColor(dynamic value) {
    if (value is int) return Color(value);
    final text = value?.toString().replaceAll('#', '').trim() ?? '';
    if (text.length == 6) {
      final parsed = int.tryParse(text, radix: 16);
      if (parsed != null) return Color(0xFF000000 | parsed);
    }
    return const Color(0xFFFFD700);
  }
}

class WaterWavePainter extends CustomPainter {
  final double animationValue;
  final double progress;
  final Color color;
  WaterWavePainter({
    required this.animationValue,
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final radius = size.width / 2;

    // حساب ارتفاع الماء بناءً على التقدم
    final waterHeight = radius * (1 - progress);

    final path = Path();
    path.moveTo(centerX - radius, centerY + radius);

    // رسم موجات الماء
    for (double x = centerX - radius; x <= centerX + radius; x += 2) {
      final normalizedX = (x - (centerX - radius)) / (2 * radius);
      final waveOffset = math.sin(
            (normalizedX * 4 * math.pi) + (animationValue * 2 * math.pi),
          ) *
          8;
      final y = centerY + radius - waterHeight + waveOffset;
      path.lineTo(x, y);
    }

    path.lineTo(centerX + radius, centerY + radius);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant WaterWavePainter oldDelegate) =>
      animationValue != oldDelegate.animationValue ||
      progress != oldDelegate.progress;
}

class SegmentedRoyalRingPainter extends CustomPainter {
  final double pulse;
  final double rotation;

  const SegmentedRoyalRingPainter({required this.pulse, required this.rotation});

  static const _spectrum = <Color>[
    Color(0xFFFF4F6D),
    Color(0xFFFF9F43),
    Color(0xFFFFD93D),
    Color(0xFF42D392),
    Color(0xFF28C7D9),
    Color(0xFF4D8DFF),
    Color(0xFF9B6BFF),
    Color(0xFFFF5FC8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width * 0.47;

    final spectrumPosition = rotation * _spectrum.length;
    final spectrumIndex = spectrumPosition.floor();
    final spectrumBlend = spectrumPosition - spectrumIndex;
    final glowColor = Color.lerp(
      _spectrum[spectrumIndex % _spectrum.length],
      _spectrum[(spectrumIndex + 1) % _spectrum.length],
      spectrumBlend,
    )!;
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = glowColor.withValues(alpha: 0.42 + (pulse * 0.36))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(center, radius, glowPaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 12; i++) {
      final segmentPosition = rotation * _spectrum.length + i;
      final currentIndex = segmentPosition.floor();
      final blend = segmentPosition - currentIndex;
      final segmentColor = Color.lerp(
        _spectrum[currentIndex % _spectrum.length],
        _spectrum[(currentIndex + 1) % _spectrum.length],
        blend,
      )!;
      final start = (i * math.pi * 2 / 12) -
          math.pi / 2 +
          (rotation * math.pi * 2);
      const sweep = math.pi * 2 / 12 * 0.62;
      ringPaint.color = segmentColor.withValues(
        alpha: i.isEven ? 0.98 : 0.78,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        ringPaint,
      );
    }

    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = glowColor.withValues(alpha: 0.34);
    canvas.drawCircle(center, radius - 13, innerPaint);
  }

  @override
  bool shouldRepaint(covariant SegmentedRoyalRingPainter oldDelegate) {
    return oldDelegate.pulse != pulse || oldDelegate.rotation != rotation;
  }
}
