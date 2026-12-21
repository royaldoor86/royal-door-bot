import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter/foundation.dart';
import '../../theme/design_tokens.dart';
import '../../theme/reusable_widgets.dart';
import '../../theme/app_theme.dart';
import '../../services/ad_manager.dart';
import '../../services/notifications_service.dart';
import '../../services/session_management_service.dart';
import '../../widgets/web_banner_ad.dart';
import 'royal_articles_page.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class RoyalTaskCenterPage extends StatefulWidget {
  const RoyalTaskCenterPage({super.key});

  @override
  State<RoyalTaskCenterPage> createState() => _RoyalTaskCenterPageState();
}

class _RoyalTaskCenterPageState extends State<RoyalTaskCenterPage> {
  final String userId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final AdManager _adManager = AdManager();
  Offset _chestOffset = const Offset(20, 500);
  int _secondsToNextChest = 0;
  BannerAd? _bannerAd;
  bool _isBannerLoaded = false;

  @override
  void initState() {
    super.initState();
    _ensureDailyTaskCycle();
    _loadBannerAd();
    _initializeChestTimer();
  }

  void _initializeChestTimer() async {
    final userDoc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
    if (userDoc.exists) {
      final lastOpen = (userDoc.data()?['last_chest_open_time'] as Timestamp?)?.toDate();
      if (lastOpen != null) {
        final now = DateTime.now();
        final difference = now.difference(lastOpen);
        if (difference.inHours < 12) {
          final remaining = const Duration(hours: 12) - difference;
          setState(() => _secondsToNextChest = remaining.inSeconds);
        } else {
          setState(() => _secondsToNextChest = 0);
        }
      } else {
        setState(() => _secondsToNextChest = 0);
      }
    }
    _startChestTimer();
  }

  Future<void> _ensureDailyTaskCycle() async {
    try {
      await SessionManagementService.executeVoidWithSessionRetry(
        'ensureRoyalTaskCycleV2',
        const {},
        timeout: const Duration(seconds: 30),
      );
    } catch (error) {
      debugPrint('Royal task cycle refresh failed: $error');
    }
  }

  void _loadBannerAd() {
    // Banner Ads not loaded on web (uses WebBannerAd instead)
    if (kIsWeb) return;

    _bannerAd = _adManager.getBannerAd(
      size: AdSize.banner,
      onAdLoaded: () => setState(() => _isBannerLoaded = true),
    );
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  void _startChestTimer() {
    Stream.periodic(const Duration(seconds: 1)).listen((_) {
      if (_secondsToNextChest > 0 && mounted) {
        setState(() => _secondsToNextChest--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF050505),
        body: StableStreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final userData =
                snapshot.data!.data() as Map<String, dynamic>? ?? {};
            final List<dynamic> completedTasks =
                userData['royal_tasks_completed'] ?? []; // قائمة المهام المكتملة

            return Stack(
              children: [
                CustomScrollView(
                  physics: const BouncingScrollPhysics(),
                  slivers: [
                    _buildRoyalHeader(userData),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                        child: Column(
                          children: [
                            const SizedBox(height: 20),
                            _buildSectionLabel('رحلة مكافآت الولاء الملكية 👑'),
                            const SizedBox(height: 10),

                            // نظام ساعة الحظ (تنبيه مرئي)
                            _buildGoldenHourStatus(),
                            const SizedBox(height: 15),

                            // بنك العملات (Savings Vault)
                            _buildSavingsVault(userData),
                            const SizedBox(height: 25),

                            // 1. مهمة إعلان فيديو (2 نقطة)
                            _buildTaskItem(
                              title: 'مشاهدة فيديو سريع',
                              subtitle: 'المهمة الأولى في رحلتك',
                              reward: '2 نقطة 🍎',
                              icon: Icons.play_circle_outline,
                              status: _getTaskStatus('video', completedTasks),
                              onTap: () => _handleTask('video'),
                            ),

                            // 2. مهمة مقال (2 نجمة)
                            _buildTaskItem(
                              title: 'قراءة مقال اليوم',
                              subtitle: 'ثقف نفسك واربح النجوم',
                              reward: '2 نجمة ⭐',
                              icon: Icons.article_outlined,
                              status: _getTaskStatus('article', completedTasks),
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const RoyalArticlesPage(
                                          taskType: 'article'))),
                            ),

                            // 3. مهمة مشاهدة مسلسل (ترقية مستوى)
                            _buildTaskItem(
                              title: 'شاهد مسلسلاً قصيراً',
                              subtitle: 'شاهد محتوى ممتع لترقية مستواك',
                              reward: 'ترقية مستوى +10 XP 📈',
                              icon: Icons.movie_filter_outlined,
                              status: _getTaskStatus('series', completedTasks),
                              onTap: () => _handleTask('series'),
                            ),

                            // 4. مهمة إعلان لعبة (4 نقاط)
                            _buildTaskItem(
                              title: 'اكتشف أحدث الألعاب',
                              subtitle: 'شاهد إعلان اللعبة المقترح',
                              reward: '4 نقطة 🍎',
                              icon: Icons.games_outlined,
                              status: _getTaskStatus('game_ad', completedTasks),
                              onTap: () => _handleTask('game_ad'),
                            ),

                            // 5. مهمة مركبة (اقرأ مقالتين)
                            _buildTaskItem(
                              title: 'تحدي القراءة الملكي',
                              subtitle: 'اقرأ مقالتين مختلفتين بالكامل',
                              reward: '4 نجمة ⭐',
                              icon: Icons.menu_book_rounded,
                              status: _getTaskStatus('article_challenge', completedTasks),
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const RoyalArticlesPage(
                                          taskType: 'article_challenge'))),
                            ),

                            // 6. مهمة مشاهدة فيديو ترفيهي
                            _buildTaskItem(
                              title: 'مشاهدة فيديو ترفيهي',
                              subtitle: 'استمتع بمحتوى ممتع وارب',
                              reward: '5 نقاط 🍎',
                              icon: Icons.play_circle_outline,
                              status: _getTaskStatus('entertainment_video', completedTasks),
                              onTap: () => _handleTask('entertainment_video'),
                            ),

                            // 7. مهمة إعلان إضافي (2 نقطة)
                            _buildTaskItem(
                              title: 'مشاهدة إعلان إضافي',
                              subtitle: 'اكسب نقاط إضافية اليومية',
                              reward: '2 نقطة 🍎',
                              icon: Icons.video_library_outlined,
                              status: _getTaskStatus('extra_ad', completedTasks),
                              onTap: () => _handleTask('extra_ad'),
                            ),

                            // 8. مهمة إعلان اليوم (2 نقطة)
                            _buildTaskItem(
                              title: 'مشاهدة إعلان اليوم',
                              subtitle: 'المكافأة اليومية الملكية',
                              reward: '2 نقطة 🍎',
                              icon: Icons.monetization_on_outlined,
                              status: _getTaskStatus('daily_ad', completedTasks),
                              onTap: () => _handleTask('daily_ad'),
                            ),

                            // 9. مهمة إعلان ثالث (2 نقطة)
                            _buildTaskItem(
                              title: 'اكتشف إعلاناً جديداً',
                              subtitle: 'مكافأة إضافية للمستخدمين النشطين',
                              reward: '2 نقطة 🍎',
                              icon: Icons.local_offer_outlined,
                              status: _getTaskStatus('discover_ad', completedTasks),
                              onTap: () => _handleTask('discover_ad'),
                            ),

                            const SizedBox(height: 100),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                _buildFloatingChest(userData),
                if (kIsWeb)
                  const Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: WebBannerAd(),
                  )
                else if (_isBannerLoaded)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      color: Colors.black,
                      height: _bannerAd!.size.height.toDouble(),
                      child: AdWidget(ad: _bannerAd!),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSavingsVault(Map<String, dynamic> userData) {
    int progress = userData['vault_progress'] ?? 0;
    double percent = (progress / 50).clamp(0.0, 1.0);
    bool isReady = progress >= 50;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isReady
              ? [const Color(0xFFD4AF37), const Color(0xFF8A6E2F)]
              : [
                  Colors.white.withValues(alpha: 0.05),
                  Colors.white.withValues(alpha: 0.02)
                ],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
            color: isReady ? Colors.amber : Colors.white.withValues(alpha: 0.1),
            width: 1.5),
        boxShadow: [
          if (isReady)
            BoxShadow(
                color: Colors.amber.withValues(alpha: 0.3),
                blurRadius: 25,
                spreadRadius: 2),
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 10,
              offset: const Offset(0, 5)),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _buildAnimatedIcon(
                isReady ? Icons.account_balance_wallet : Icons.lock_outline,
                color: isReady ? Colors.white : Colors.amber,
                lottieUrl: isReady
                    ? 'https://assets10.lottiefiles.com/packages/lf20_t9m64r.json'
                    : 'https://assets10.lottiefiles.com/packages/lf20_5n8ybe.json',
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('بنك العملات الملكي 🏦',
                        style: TextStyle(
                            color: isReady ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                            fontFamily: 'Orbitron')),
                    const SizedBox(height: 4),
                    Text(
                        isReady
                            ? 'مبروك! الخزنة ممتلئة بالذهب'
                            : 'اجمع 50 نشاطاً لفتح الخزنة ($progress/50)',
                        style: TextStyle(
                            fontSize: 11,
                            color: isReady ? Colors.black87 : Colors.white60,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              if (isReady)
                const Text('5 🍎 + 5 ⭐',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                        fontSize: 16)),
            ],
          ),
          const SizedBox(height: 20),
          _buildRoyalProgressBar(percent, isReady),
        ],
      ),
    );
  }

  Widget _buildAnimatedIcon(IconData icon,
      {required Color color, String? lottieUrl}) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        shape: BoxShape.circle,
      ),
      child: lottieUrl != null
          ? Lottie.network(
              lottieUrl,
              width: 60,
              height: 60,
              errorBuilder: (context, error, stackTrace) =>
                  Icon(icon, color: color, size: 35),
            )
          : Icon(icon, color: color, size: 35),
    );
  }

  Widget _buildRoyalProgressBar(double percent, bool isReady) {
    return Stack(
      children: [
        Container(
          height: 12,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 800),
          height: 12,
          width: (MediaQuery.of(context).size.width - 70) * percent,
          decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: isReady
                    ? [Colors.white, Colors.amberAccent]
                    : [const Color(0xFFD4AF37), const Color(0xFFF9D423)]),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.5),
                  blurRadius: 10,
                  spreadRadius: 1)
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGoldenHourStatus() {
    final now = DateTime.now();
    bool isGolden = now.hour >= 21 && now.hour < 22;
    if (!isGolden) return const SizedBox.shrink();

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(seconds: 1),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.amber.shade700.withValues(alpha: 0.2),
                Colors.orange.shade800.withValues(alpha: 0.1)
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: Colors.amber.withValues(alpha: 0.4), width: 1.5),
            boxShadow: [
              BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.1),
                  blurRadius: 20,
                  spreadRadius: 1)
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildPulsingIcon(Icons.bolt, color: Colors.amber),
              const SizedBox(width: 15),
              const Expanded(
                child: Text('ساعة الحظ مفعلة! المكافآت مضاعفة 🔥',
                    style: TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        fontFamily: 'Cairo')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPulsingIcon(IconData icon, {required Color color}) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.8, end: 1.2),
      duration: const Duration(milliseconds: 600),
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        child: Icon(icon, color: color, size: 28),
      ),
    );
  }

  Widget _buildRoyalHeader(Map<String, dynamic> userData) {
    return SliverAppBar(
      expandedHeight: 220,
      pinned: true,
      stretch: true,
      backgroundColor: const Color(0xFF050505),
      leading: IconButton(
          icon:
              const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context)),
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [
          StretchMode.zoomBackground,
          StretchMode.blurBackground
        ],
        background: Stack(
          alignment: Alignment.center,
          children: [
            // Premium background design
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF1E3C72),
                    Color(0xFF2A5298),
                    Color(0xFF050505)
                  ],
                ),
              ),
            ),
            // Floating particles or subtle light
            Positioned(
              top: -50,
              right: -50,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.amber.withValues(alpha: 0.05),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.1),
                          blurRadius: 100,
                          spreadRadius: 50)
                    ]),
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 50),
                const Text('مركز المهام الملكي 🍎',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'Orbitron',
                        letterSpacing: 1.2)),
                const SizedBox(height: 8),
                const Text('أكمل المهام واجمع الكنوز اليومية',
                    style: TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 25),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _balanceBadge('${userData['points'] ?? 0}', Icons.circle,
                        Colors.cyanAccent),
                    const SizedBox(width: 15),
                    _balanceBadge(
                        '${userData['stars'] ?? 0}', Icons.stars, Colors.amber),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _balanceBadge(String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
              color: color.withValues(alpha: 0.1),
              blurRadius: 15,
              spreadRadius: 1)
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Text(val,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  fontFamily: 'Orbitron')),
        ],
      ),
    );
  }

  String _getTaskStatus(String taskType, List<dynamic> completedTasks) {
    if (completedTasks.contains(taskType)) return 'completed';
    return 'available';
  }

  Widget _buildTaskItem(
      {required String title,
      required String subtitle,
      required String reward,
      required IconData icon,
      required String status,
      required VoidCallback onTap}) {
    final isCompleted = status == 'completed';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(24),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.08), width: 1),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  DesignTokens.primaryGold.withValues(alpha: 0.2),
                  Colors.transparent
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(
                  color: DesignTokens.primaryGold.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: DesignTokens.primaryGold, size: 28),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        fontFamily: 'Cairo')),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                        fontSize: 11)),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.greenAccent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(reward,
                      style: const TextStyle(
                          color: Colors.greenAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          ),
          RoyalButton(
            label: isCompleted ? 'مكتملة' : 'ابدأ',
            onPressed: isCompleted ? () {} : onTap,
            width: 75,
            height: 38,
            fontSize: 12,
            gradient: isCompleted
                ? const [Color(0xFF2E7D32), Color(0xFF1B5E20)]
                : const [Color(0xFFD4AF37), Color(0xFF8A6E2F)],
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingChest(Map<String, dynamic> userData) {
    bool isReady = _secondsToNextChest == 0;
    return Positioned(
      left: _chestOffset.dx,
      top: _chestOffset.dy,
      child: GestureDetector(
        onPanUpdate: (details) => setState(() => _chestOffset += details.delta),
        onTap: () => isReady ? _openChest(userData) : null,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.8, end: 1.0),
          duration: const Duration(seconds: 1),
          curve: Curves.easeInOut,
          builder: (context, scale, child) => Transform.scale(
            scale: isReady ? scale : 1.0,
            child: Column(
              children: [
                _buildAnimatedIcon(
                  isReady ? Icons.card_giftcard : Icons.hourglass_empty,
                  color: isReady ? Colors.amber : Colors.white38,
                  lottieUrl: isReady
                      ? 'https://assets10.lottiefiles.com/packages/lf20_t9m64r.json'
                      : 'https://assets10.lottiefiles.com/packages/lf20_5n8ybe.json',
                ),
                const SizedBox(height: 5),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: isReady
                              ? [Colors.green, Colors.teal]
                              : [Colors.black54, Colors.black87]),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                          color: isReady ? Colors.greenAccent : Colors.white10),
                      boxShadow: [
                        if (isReady)
                          BoxShadow(
                              color: Colors.green.withValues(alpha: 0.4),
                              blurRadius: 10)
                      ]),
                  child: Text(
                      isReady
                          ? 'افتح الكنز!'
                          : _formatTimer(_secondsToNextChest),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openChest(Map<String, dynamic> userData) async {
    // أعد جلب الوثيقة طازجة — الـsnapshot قد يكون قديماً ويفوت فحص الـcooldown
    Map<String, dynamic> fresh = userData;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get(const GetOptions(source: Source.server));
      if (doc.exists) {
        fresh = doc.data() ?? userData;
      }
    } catch (_) {}

    if (!mounted) return;
    final now = DateTime.now();
    final lastOpen =
        (fresh['last_chest_open_time'] as Timestamp?)?.toDate();

    if (lastOpen != null) {
      final difference = now.difference(lastOpen);
      if (difference.inHours < 12) {
        final remaining = const Duration(hours: 12) - difference;
        AppTheme.showInfoSnackbar(context,
            'يجب الانتظار ${remaining.inHours} ساعة و ${remaining.inMinutes % 60} دقيقة لفتح الكنز مجدداً ⏳');
        setState(() =>
            _secondsToNextChest = remaining.inSeconds > 0
                ? remaining.inSeconds
                : 1);
        return;
      }
    }

    try {
      final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('claimRoyalChest');
      final result = await callable.call({});
      final rewardType =
          (result.data as Map?)?['rewardType']?.toString() ?? 'stars';

      setState(() => _secondsToNextChest = 12 * 3600); // 12 ساعة
      if (mounted) {
        HapticFeedback.vibrate(); // اهتزاز مميز عند فتح الكنز
        AppTheme.showSuccessSnackbar(context,
            'مبروك! عثرت على 5 ${rewardType == 'stars' ? 'نجوم' : 'نقاط'} 🎁');
        // إظهار إعلان ملء الشاشة بعد فتح الكنز
        _adManager.showInterstitialAd();
      }

      // جدولة إشعار بعد 12 ساعة
      NotificationsService.sendNotification(
        userId: userId,
        title: 'الكنز الملكي جاهز! 🎁',
        message: 'لقد مر 12 ساعة، الذهب ينتظرك الآن في مركز المهام ✨',
        type: 'chest_ready',
      );
    } catch (e) {
      if (mounted) {
        // أظهر رسالة السيرفر النظيفة (مثل "يجب الانتظار 12 ساعة") بدل الـstack trace
        String msg = 'تعذر فتح الكنز، حاول لاحقاً';
        final m = RegExp(r'يجب الانتظار[^\n]*').firstMatch(e.toString());
        if (m != null) {
          msg = m.group(0)!;
        } else if (e is FirebaseFunctionsException &&
            (e.message?.isNotEmpty ?? false)) {
          msg = e.message!;
        }
        AppTheme.showErrorSnackbar(context, msg);
      }
    }
  }

  void _handleTask(String type) async {
    if (kIsWeb) {
      await showWebBannerAdDialog(context);
      if (mounted) {
        AppTheme.showErrorSnackbar(
          context,
          'مكافآت الإعلان الموثقة متاحة عبر تطبيق الهاتف فقط',
        );
      }
      return;
    }

    if (userId.isEmpty) {
      AppTheme.showErrorSnackbar(context, 'يرجى تسجيل الدخول أولاً');
      return;
    }

    try {
      final session = await SessionManagementService.executeWithSessionRetry<
          Map<String, dynamic>>(
        'createRoyalTaskAdSession',
        {'taskType': type},
        timeout: const Duration(seconds: 30),
      );
      final sessionId = session['sessionId'];
      if (sessionId is! String || sessionId.isEmpty) {
        throw StateError('تعذر تجهيز جلسة التحقق للإعلان');
      }

      await _adManager.showRewardedAd(
        ssvUserId: userId,
        ssvCustomData: sessionId,
        onUserEarnedReward: (reward) async {
          if (reward == null) {
            if (mounted) {
              AppTheme.showErrorSnackbar(
                  context, 'لم يثبت إكمال الإعلان، لم تُمنح المكافأة');
            }
            return;
          }
          if (mounted) {
            AppTheme.showSuccessSnackbar(
              context,
              'اكتمل الإعلان، جارٍ التحقق من المكافأة',
            );
          }
        },
        onAdFailed: () => AppTheme.showErrorSnackbar(
            context, 'الإعلان غير جاهز حالياً، يرجى المحاولة بعد قليل'),
      );
    } catch (error) {
      debugPrint('Royal task ad session failed: $error');
      if (mounted) {
        AppTheme.showErrorSnackbar(context, 'تعذر تجهيز الإعلان، حاول مرة أخرى');
      }
    }
  }

  String _formatTimer(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  Widget _buildSectionLabel(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 15, 0, 12),
      child: Align(
          alignment: Alignment.centerRight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      fontFamily: 'Cairo')),
              const SizedBox(height: 4),
              Container(
                  width: 40,
                  height: 3,
                  decoration: BoxDecoration(
                      color: DesignTokens.primaryGold,
                      borderRadius: BorderRadius.circular(10))),
            ],
          )));
}
