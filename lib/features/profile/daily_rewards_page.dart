import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:confetti/confetti.dart';
import '../../services/firestore_service.dart';
import '../../services/daily_login_service.dart';
import 'dart:math' as math;

class DailyRewardsPage extends StatefulWidget {
  const DailyRewardsPage({super.key});

  @override
  State<DailyRewardsPage> createState() => _DailyRewardsPageState();
}

class _DailyRewardsPageState extends State<DailyRewardsPage>
    with TickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  final AudioPlayer _audioPlayer = AudioPlayer();
  late ConfettiController _confettiController;

  int _rawStreak = 0;
  bool _canClaim = false;
  bool _isSyncing = false;
  bool _showClaimAnimation = false;
  String _rewardText = '';
  DateTime? _lastClaimedAt;

  final List<Map<String, dynamic>> rewards = [
    {'day': 1, 'val': '10', 'type': 'coin', 'icon': Icons.star_rounded, 'color': const Color(0xFFFFD700)},
    {'day': 2, 'val': '5', 'type': 'point', 'icon': Icons.auto_awesome, 'color': const Color(0xFF00BCD4)},
    {'day': 3, 'val': '15', 'type': 'coin', 'icon': Icons.star_rounded, 'color': const Color(0xFFFFEB3B)},
    {'day': 4, 'val': '10', 'type': 'point', 'icon': Icons.auto_awesome, 'color': const Color(0xFF00BCD4)},
    {'day': 5, 'val': '20', 'type': 'coin', 'icon': Icons.star_rounded, 'color': const Color(0xFFFF5722)},
    {'day': 6, 'val': '15', 'type': 'point', 'icon': Icons.auto_awesome, 'color': const Color(0xFF00BCD4)},
    {'day': 7, 'val': '10+10+1', 'type': 'mega', 'icon': Icons.card_giftcard, 'color': const Color(0xFF9C27B0)},
  ];

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final status = await _firestoreService.getDailyRewardStatus(user.uid);
        if (mounted) {
          setState(() {
            _rawStreak = (status['streak'] ?? 0).toInt();
            final lastClaimed = status['lastClaimed'];
            _lastClaimedAt = lastClaimed?.toDate();

            if (_lastClaimedAt == null) {
              _canClaim = true;
            } else {
              final difference = DateTime.now().difference(_lastClaimedAt!);
              // يمكن الاستلام بعد 24 ساعة من آخر استلام
              _canClaim = difference.inHours >= 24;
            }
          });
        }
      } catch (e) {
        debugPrint("Error loading status: $e");
        // في حالة الخطأ لا نعيد تعيين السلسلة — نُبقي الحالة الحالية
        // ونعطّل الاستلام حتى لا يظهر خطأ already-exists من السيرفر
        if (mounted) {
          setState(() {
            _canClaim = false;
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _confettiController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playSound(String path) async {
    if (kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) return;
    try {
      await _audioPlayer.play(AssetSource(path));
    } catch (e) {
      debugPrint("Error playing sound $path: $e");
    }
  }

  String _getRemainingTime() {
    if (_lastClaimedAt == null) return "جاهز";
    final nextClaim = _lastClaimedAt!.add(const Duration(hours: 24));
    final diff = nextClaim.difference(DateTime.now());
    if (diff.isNegative) return "جاهز";
    return "${diff.inHours}س ${diff.inMinutes % 60}د";
  }

  /// التنبؤ بالستريك التالي محلياً لمطابقة منطق السيرفر (فرق يوم تقويمي)
  int _predictNextStreak() {
    if (_lastClaimedAt == null) return 1;
    final dayDiff = DateUtils.dateOnly(DateTime.now())
        .difference(DateUtils.dateOnly(_lastClaimedAt!))
        .inDays;
    return dayDiff == 1 ? _rawStreak + 1 : 1;
  }

  /// نص المكافأة المتوقع بناءً على نفس جدول السيرفر (دورة 7 أيام)
  String _rewardTextForStreak(int streak) {
    switch ((streak - 1) % 7) {
      case 0:
        return '10 نجوم';
      case 1:
        return '5 نقاط';
      case 2:
        return '15 نجمة';
      case 3:
        return '10 نقاط';
      case 4:
        return '20 نجمة';
      case 5:
        return '15 نقطة';
      default:
        return '10 نجوم + 10 نقاط + 1 XP';
    }
  }

  String _rewardTextFromResult(Map<String, dynamic> result) {
    final parts = <String>[];
    final stars = (result['stars'] as num?)?.toInt() ?? 0;
    final points = (result['points'] as num?)?.toInt() ?? 0;
    final xp = (result['xp'] as num?)?.toInt() ?? 0;
    if (stars > 0) parts.add('$stars ${stars == 1 ? "نجمة" : "نجوم"}');
    if (points > 0) parts.add('$points ${points == 1 ? "نقطة" : "نقاط"}');
    if (xp > 0) parts.add('$xp XP');
    return parts.isEmpty ? 'مكافأة' : parts.join(' + ');
  }

  /// استلام فوري: نظهر النتيجة مباشرة ثم نزامن مع السيرفر في الخلفية
  Future<void> _claimReward() async {
    if (_isSyncing || !_canClaim) return;
    _playSound('sounds/popup.mp3');

    final predictedStreak = _predictNextStreak();
    setState(() {
      _isSyncing = true;
      _rawStreak = predictedStreak;
      _lastClaimedAt = DateTime.now();
      _canClaim = false;
      _showClaimAnimation = true;
      _rewardText = _rewardTextForStreak(predictedStreak);
    });
    _confettiController.play();

    try {
      final result = await DailyLoginService.claimDailyLogin();
      if (mounted) {
        // تصحيح الحالة بالقيم الفعلية من السيرفر
        setState(() {
          _rawStreak = (result['streak'] as num?)?.toInt() ?? predictedStreak;
          _rewardText = _rewardTextFromResult(result);
        });
      }
    } catch (e) {
      if (mounted) {
        String errorMsg = e.toString();
        if (errorMsg.contains('already-exists')) {
          errorMsg = 'لقد استلمت مكافأة اليوم بالفعل';
        } else {
          errorMsg = 'حدث خطأ';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Colors.redAccent),
        );
        // إعادة مزامنة الحالة الحقيقية من السيرفر
        await _loadStatus();
        if (mounted) setState(() => _showClaimAnimation = false);
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _showClaimAnimation = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1a1a2e),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF2d1b4e),
                  Color(0xFF1a1a2e),
                  Color(0xFF0f0f1a),
                ],
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  _buildHeaderDecoration(),
                  const SizedBox(height: 20),
                  _buildTitle(),
                  const SizedBox(height: 8),
                  _buildSubtitle(),
                  const SizedBox(height: 24),
                  _buildRewardsGrid(),
                  const SizedBox(height: 24),
                  _buildClaimButton(),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
          if (_showClaimAnimation)
            _build3DClaimOverlay(_rewardText),
          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confettiController,
              blastDirection: math.pi / 2,
              blastDirectionality: BlastDirectionality.explosive,
              particleDrag: 0.05,
              emissionFrequency: 0.02,
              numberOfParticles: 50,
              gravity: 0.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderDecoration() {
    return SizedBox(
      height: 80,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 0,
            child: Container(
              width: 150,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(75),
              ),
              child: const Icon(
                Icons.nights_stay,
                color: Colors.amber,
                size: 40,
              ),
            ),
          ),
          Positioned(
            top: 10,
            left: 20,
            child: Icon(Icons.star, color: Colors.amber.withValues(alpha: 0.6), size: 12),
          ),
          Positioned(
            top: 20,
            right: 30,
            child: Icon(Icons.star, color: Colors.amber.withValues(alpha: 0.4), size: 10),
          ),
          Positioned(
            top: 5,
            right: 60,
            child: Icon(Icons.star, color: Colors.amber.withValues(alpha: 0.5), size: 8),
          ),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    return const Text(
      'المكافأة اليومية',
      style: TextStyle(
        color: Colors.white,
        fontSize: 28,
        fontWeight: FontWeight.bold,
        letterSpacing: 1,
      ),
    );
  }

  Widget _buildSubtitle() {
    return Text(
      'يمكن للمستوى الأعلى فتح المزيد من المكافآت',
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.7),
        fontSize: 14,
      ),
    );
  }

  Widget _buildRewardsGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.85,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: 7,
      itemBuilder: (context, index) {
        final reward = rewards[index];
        // حساب اليوم الحالي في الأسبوع (1-7)
        final currentDayInWeek = (_rawStreak % 7) + 1;
        // الأيام المستلمة هي الأيام قبل اليوم الحالي
        final isClaimed = index < (currentDayInWeek - 1);
        // اليوم الحالي هو اليوم الذي يجب استلامه (مستقل عن حالة الاستلام)
        final isCurrent = index == (currentDayInWeek - 1);
        // الأيام المغلقة هي بعد اليوم الحالي
        final isLocked = index >= currentDayInWeek;

        return _buildRewardCard(reward, isClaimed, isCurrent, isLocked, index);
      },
    );
  }

  Widget _buildRewardCard(Map<String, dynamic> reward, bool isClaimed,
      bool isCurrent, bool isLocked, int index) {
    return Container(
      decoration: BoxDecoration(
        gradient: isCurrent
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFD700),
                  Color(0xFFFFA500),
                  Color(0xFFFF8C00),
                ],
              )
            : isClaimed
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.green.withValues(alpha: 0.4),
                      Colors.green.withValues(alpha: 0.2),
                      Colors.green.withValues(alpha: 0.1),
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.1),
                      Colors.white.withValues(alpha: 0.05),
                      Colors.black.withValues(alpha: 0.2),
                    ],
                  ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCurrent
              ? Colors.amber
              : isClaimed
                  ? Colors.green.withValues(alpha: 0.6)
                  : Colors.white.withValues(alpha: 0.2),
          width: isCurrent ? 3 : 1.5,
        ),
        boxShadow: isCurrent
            ? [
                BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.5),
                  blurRadius: 20,
                  spreadRadius: 3,
                  offset: const Offset(0, 5),
                ),
              ]
            : isClaimed
                ? [
                    BoxShadow(
                      color: Colors.green.withValues(alpha: 0.3),
                      blurRadius: 15,
                      spreadRadius: 2,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ],
      ),
      child: Stack(
        children: [
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'يوم ${reward['day']}',
                style: TextStyle(
                  color: isCurrent ? Colors.black87 : Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: 55,
                height: 55,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isLocked
                        ? [
                            Colors.white.withValues(alpha: 0.1),
                            Colors.white.withValues(alpha: 0.05),
                          ]
                        : [
                            reward['color'].withValues(alpha: 0.4),
                            reward['color'].withValues(alpha: 0.2),
                          ],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isLocked
                        ? Colors.white.withValues(alpha: 0.1)
                        : reward['color'].withValues(alpha: 0.5),
                    width: 2,
                  ),
                  boxShadow: isLocked
                      ? null
                      : [
                          BoxShadow(
                            color: reward['color'].withValues(alpha: 0.4),
                            blurRadius: 15,
                            spreadRadius: 2,
                          ),
                        ],
                ),
                child: Icon(
                  reward['icon'],
                  color: isLocked
                      ? Colors.white.withValues(alpha: 0.2)
                      : isClaimed
                          ? Colors.green
                          : reward['color'],
                  size: 30,
                ),
              ),
              const SizedBox(height: 6),
              if (index == 6)
                Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_awesome, size: 7, color: isCurrent ? Colors.black54 : Colors.purple),
                        const SizedBox(width: 3),
                        Text(
                          reward['val'],
                          style: TextStyle(
                            color: isCurrent ? Colors.black87 : Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    const Text(
                      'صندوق الكنز',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 8,
                      ),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (reward['type'] == 'coin')
                      Icon(Icons.circle, size: 8, color: isCurrent ? Colors.black54 : Colors.amber),
                    if (reward['type'] == 'point')
                      Icon(Icons.circle, size: 8, color: isCurrent ? Colors.black54 : Colors.cyan),
                    const SizedBox(width: 4),
                    Text(
                      reward['val'],
                      style: TextStyle(
                        color: isCurrent ? Colors.black87 : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
            ],
              ),
            ),
          ),
          if (isClaimed)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Colors.green, Colors.lightGreen],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.green.withValues(alpha: 0.5),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.check,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          if (isLocked && index > 0)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.nights_stay,
                  color: Colors.white.withValues(alpha: 0.4),
                  size: 14,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildClaimButton() {
    return Container(
      width: double.infinity,
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: _canClaim
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFD700),
                  Color(0xFFFFA500),
                  Color(0xFFFF8C00),
                ],
              )
            : null,
        color: _canClaim ? null : Colors.grey.withValues(alpha: 0.3),
        boxShadow: _canClaim
            ? [
                BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.5),
                  blurRadius: 20,
                  spreadRadius: 3,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _canClaim && !_isSyncing ? _claimReward : null,
          borderRadius: BorderRadius.circular(30),
          child: Center(
            child: _isSyncing
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                : Text(
                    'استلام',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: _canClaim ? Colors.black87 : Colors.white54,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _build3DClaimOverlay(String rewardText) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Container(
            color: Colors.black.withValues(alpha: 0.7 * value),
            child: Center(
              child: Transform.scale(
                scale: value,
                child: Container(
                  width: 240,
                  height: 300,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF2D0B5A),
                        Color(0xFF1A0533),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.7),
                      width: 4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withValues(alpha: 0.6),
                        blurRadius: 50,
                        spreadRadius: 15,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.amber, Colors.yellow, Colors.orange],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.amber.withValues(alpha: 0.7),
                              blurRadius: 30,
                              spreadRadius: 8,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.diamond,
                          color: Colors.white,
                          size: 60,
                        ),
                      ),
                      const SizedBox(height: 28),
                      const Text(
                        'مبروك! 👑',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'تم استلام الكنز الملكي',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '+$rewardText',
                        style: const TextStyle(
                          color: Colors.amber,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
