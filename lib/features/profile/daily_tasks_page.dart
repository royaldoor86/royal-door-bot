import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/daily_tasks_service.dart';
import '../../services/ad_manager.dart';
import '../../services/session_management_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class DailyTasksPage extends StatefulWidget {
  const DailyTasksPage({super.key});

  @override
  State<DailyTasksPage> createState() => _DailyTasksPageState();
}

class _DailyTasksPageState extends State<DailyTasksPage> {
  List<Map<String, dynamic>> _tasks = [];
  bool _loading = true;
  Map<String, dynamic> _userTasks = {};
  String? _loadingTaskId;

  @override
  void initState() {
    super.initState();
    _initializeApp();
    AdManager().loadRewardedAd();
  }

  Future<void> _initializeApp() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _listenUserTasks();
      }
      await _loadTasks();
    } catch (e) {
      debugPrint("Error initializing DailyTasks: $e");
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _showAdAndComplete(String taskId) async {
    if (_loadingTaskId != null) return;
    setState(() => _loadingTaskId = taskId);

    try {
      await SessionManagementService.refreshAuthenticatedUser();
    } catch (e) {
      if (mounted) setState(() => _loadingTaskId = null);
      Fluttertoast.showToast(msg: e.toString());
      return;
    }

    if (!AdManager().isLoaded) {
      debugPrint('Ad not loaded, attempting to load now...');
      AdManager().loadRewardedAd();
      Fluttertoast.showToast(msg: "جاري تجهيز الإعلان.. يرجى الانتظار ثواني");
      
      // Wait a bit to see if ad loads
      int attempts = 0;
      while (attempts < 10 && !AdManager().isLoaded && mounted) {
        await Future.delayed(const Duration(milliseconds: 800));
        attempts++;
      }

      if (!AdManager().isLoaded) {
        if (mounted) setState(() => _loadingTaskId = null);
        Fluttertoast.showToast(msg: "الإعلان غير جاهز حالياً، حاول مرة أخرى بعد قليل");
        return;
      }
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !mounted) {
      if (mounted) setState(() => _loadingTaskId = null);
      return;
    }

    try {
      final sessionId = await DailyTasksService.createTaskAdSession(taskId);
      if (!mounted) return;
      await AdManager().showRewardedAd(
        ssvUserId: user.uid,
        ssvCustomData: sessionId,
        onUserEarnedReward: (RewardItem? reward) async {
          if (reward == null) {
            if (mounted) setState(() => _loadingTaskId = null);
            Fluttertoast.showToast(msg: 'لم يكتمل الإعلان، لم تُمنح المكافأة');
            return;
          }
          if (mounted) setState(() => _loadingTaskId = null);
          Fluttertoast.showToast(
            msg: 'تم تسجيل الإعلان، جارٍ التحقق من المكافأة',
            backgroundColor: Colors.green,
          );
        },
        onAdFailed: () {
          if (mounted) setState(() => _loadingTaskId = null);
          Fluttertoast.showToast(msg: "حدث خطأ في عرض الإعلان");
        },
      );
    } catch (e) {
      if (mounted) setState(() => _loadingTaskId = null);
      Fluttertoast.showToast(msg: 'تعذر تجهيز مكافأة المهمة: $e');
    }
  }

  Future<void> _loadTasks() async {
    try {
      final tasks = await DailyTasksService.fetchTasksTemplate(lang: 'ar')
          .timeout(const Duration(seconds: 10), onTimeout: () => []);

      if (mounted) {
        setState(() {
          _tasks = tasks.isEmpty ? _getDefaultTasks() : tasks;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _tasks = _getDefaultTasks();
          _loading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> _getDefaultTasks() {
    return [
      {
        'category': 'المهام الملكية اليومية',
        'tasks': List.generate(10, (i) => {
          'id': 'ad_task_${i + 1}',
          'title': 'المهمة ${i + 1}: دعم المملكة',
          'desc': '${[5, 5, 7, 7, 10, 10, 12, 12, 15, 20][i]} ${i % 2 == 0 ? "نجمة ⭐" : "نقطة 🍎"}',
          'type': i % 2 == 0 ? 'star' : 'point',
          'reward': [5, 5, 7, 7, 10, 10, 12, 12, 15, 20][i],
          'order': i + 1
        })
      }
    ];
  }

  void _listenUserTasks() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    DailyTasksService.dailyTasksStream(user.uid).listen((snap) {
      if (mounted) {
        // Fix: If snapshot doesn't exist (doc deleted for reset), clear the tasks
        setState(() => _userTasks = snap.exists ? (snap.data() ?? {}) : {});
      }
    }, onError: (e) => debugPrint("Error listening to user tasks: $e"));
  }

  bool _isTaskLocked(Map<String, dynamic> task) {
    int order = task['order'] ?? 0;
    if (order <= 1) return false;
    for (var category in _tasks) {
      final List tasksList = category['tasks'] ?? [];
      for (var t in tasksList) {
        if (t['order'] == order - 1) {
          String prevTaskId = t['id'] ?? t['title'] ?? '';
          return _userTasks[prevTaskId] != true;
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF14081F),
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverAppBar(
              expandedHeight: 180.0,
              pinned: true,
              backgroundColor: const Color(0xFF1A0A2E),
              elevation: 0,
              centerTitle: true,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
              flexibleSpace: FlexibleSpaceBar(
                centerTitle: true,
                titlePadding: const EdgeInsets.only(bottom: 20),
                title: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('المهمات الملكية اليومية',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            fontFamily: 'Cairo')),
                    const SizedBox(height: 8),
                    _buildHeaderBalance(user),
                  ],
                ),
                background: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF4A148C), Color(0xFF14081F)],
                    ),
                  ),
                  child: const Center(
                    child: Opacity(
                      opacity: 0.1,
                      child: Icon(Icons.stars_rounded,
                          size: 200, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            if (_loading)
              const SliverFillRemaining(
                child: Center(
                    child:
                        CircularProgressIndicator(color: Colors.purpleAccent)),
              )
            else
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildOverallProgressSection(),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 10),
                      itemCount: _tasks.length,
                      itemBuilder: (context, index) {
                        final List tasksList = _tasks[index]['tasks'] ?? [];
                        return Column(
                          children: tasksList
                              .map<Widget>((task) => _buildTaskCard(
                                  Map<String, dynamic>.from(task)))
                              .toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBalance(User? user) {
    if (user == null) return const SizedBox();
    return StableStreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final userData = snapshot.data!.data() as Map<String, dynamic>?;
        final stars = userData?['stars'] ?? 0;
        final points = userData?['points'] ?? 0;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${stars.toInt()}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
            const SizedBox(width: 4),
            const Icon(Icons.stars_rounded, color: Colors.amber, size: 16),
            const SizedBox(width: 15),
            Text('${points.toInt()}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
            const SizedBox(width: 4),
            const Icon(Icons.circle, color: Colors.blueAccent, size: 16),
          ],
        );
      },
    );
  }

  Widget _buildOverallProgressSection() {
    int total = 0, done = 0;
    for (final category in _tasks) {
      final List tasksList = category['tasks'] ?? [];
      for (final task in tasksList) {
        total++;
        if (_userTasks[task['id'] ?? ''] == true) done++;
      }
    }
    double percent = total > 0 ? done / total : 0.0;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          boxShadow: const [
            BoxShadow(
                color: Colors.black26, blurRadius: 10, offset: Offset(0, 5))
          ]),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('إنجاز المهام اليومي',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Cairo')),
              Text('${(percent * 100).toInt()}%',
                  style: const TextStyle(
                      color: Colors.amber,
                      fontWeight: FontWeight.w900,
                      fontSize: 22)),
            ],
          ),
          const SizedBox(height: 15),
          Stack(
            children: [
              Container(
                  height: 12,
                  decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(10))),
              AnimatedContainer(
                duration: const Duration(milliseconds: 800),
                height: 12,
                width: (MediaQuery.of(context).size.width - 80) * percent,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF9C27B0), Color(0xFF2196F3)]),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.purpleAccent.withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 1)
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task) {
    String taskId = task['id'] ?? '';
    bool isDone = _userTasks[taskId] == true;
    bool isLocked = _isTaskLocked(task);
    Color rewardColor = task['type'] == 'point'
        ? Colors.blueAccent
        : (task['type'] == 'xp' ? Colors.purpleAccent : Colors.amber);

    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: isLocked ? 0.02 : 0.05),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
            color: isDone
                ? Colors.green.withValues(alpha: 0.5)
                : (isLocked
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.white.withValues(alpha: 0.1)),
            width: isDone ? 2 : 1),
      ),
      child: Row(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: (isLocked ? Colors.grey : rewardColor)
                      .withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                    isLocked
                        ? Icons.lock
                        : (task['type'] == 'point'
                            ? Icons.circle
                            : (task['type'] == 'xp'
                                ? Icons.auto_awesome
                                : Icons.stars_rounded)),
                    color: isLocked ? Colors.white24 : rewardColor,
                    size: 28),
              ),
              if (isDone)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    decoration: BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.black, width: 2)),
                    child:
                        const Icon(Icons.check, color: Colors.white, size: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 15),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(task['title'] ?? '',
                  style: TextStyle(
                      color: isLocked ? Colors.white38 : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      fontFamily: 'Cairo')),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text("الجائزة: ",
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.4),
                          fontSize: 11)),
                  Text(task['desc'] ?? '',
                      style: TextStyle(
                          color: isLocked ? Colors.white24 : rewardColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ]),
          ),
          _buildActionButton(task, isDone, isLocked),
        ],
      ),
    );
  }

  Widget _buildActionButton(
      Map<String, dynamic> task, bool isDone, bool isLocked) {
    String taskId = task['id'] ?? '';
    if (isDone) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.withValues(alpha: 0.3))),
        child: const Text('مكتمل',
            style: TextStyle(
                color: Colors.green,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                fontFamily: 'Cairo')),
      );
    }

    if (isLocked) {
      return Container(
        padding: const EdgeInsets.all(10),
        child: const Icon(Icons.lock_outline, color: Colors.white12, size: 24),
      );
    }

    return StableStreamBuilder<bool>(
      stream: AdManager().adStatusStream,
      builder: (context, snapshot) {
        bool isAdReady = AdManager().isLoaded;
        bool isAdLoading = AdManager().isLoading;
        bool thisTaskLoading = _loadingTaskId == taskId;

        return SizedBox(
          height: 45,
          child: ElevatedButton(
            // Fix: Button is now clickable even if ad is not ready, to trigger load attempt
            onPressed: (_loadingTaskId == null)
                ? () => _showAdAndComplete(taskId)
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: isAdReady ? Colors.amber : Colors.white10,
              foregroundColor: isAdReady ? Colors.black : Colors.white38,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: (thisTaskLoading || (isAdLoading && !isAdReady))
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(isAdReady ? Icons.play_circle_fill : Icons.refresh, size: 18),
                      const SizedBox(width: 8),
                      Text(isAdReady ? 'شاهد' : 'تجهيز..',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              fontFamily: 'Cairo')),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
