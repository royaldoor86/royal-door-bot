import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/acoura_service.dart';
import '../../services/unity_bridge.dart';
import '../../services/unity_game_service.dart';

enum GameStatus {
  waiting,
  playing,
  won,
  lost,
  completed,
  error,
}

/// شاشة Unity الشاملة لإدارة وعرض جميع ألعاب Unity المتعددة
class UnityGameScreen extends StatefulWidget {
  final UnityGameConfig? gameConfig;
  final Map<String, dynamic>? initialGameData;

  const UnityGameScreen({
    super.key,
    this.gameConfig,
    this.initialGameData,
  });

  @override
  State<UnityGameScreen> createState() => _UnityGameScreenState();
}

class _UnityGameScreenState extends State<UnityGameScreen> {
  late UnityGameConfig _config;

  String _playerName = 'اللاعب';
  String? _playerPhotoUrl;
  int _playerPoints = 0;
  bool _isLoadingProfile = true;
  GameStatus _gameStatus = GameStatus.waiting;
  String? _statusMessage;
  bool _rewardProcessed = false;

  StreamSubscription? _roomFailedSubscription;
  StreamSubscription? _gameFinishedSubscription;
  StreamSubscription? _backToGamesSubscription;
  StreamSubscription<DocumentSnapshot>? _userPointsSubscription;

  @override
  void initState() {
    super.initState();

    // تعيين الوضع الأفقي للشاشة عند فتح Unity
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    // إعداد التهيئة الافتراضية للعبة
    final initialData = widget.initialGameData ?? const {};
    _config = widget.gameConfig ??
        UnityGameConfig(
          gameId: (initialData['gameId'] as String?) ?? 'royal_snake',
          gameName: (initialData['gameName'] as String?) ?? 'Royal Unity Game',
          bundlePath: (initialData['bundlePath'] as String?) ?? '',
          sceneName: (initialData['sceneName'] as String?) ?? '',
          entryCost: (initialData['entryCost'] is num)
              ? (initialData['entryCost'] as num).toInt()
              : 100,
          winReward: (initialData['winReward'] is num)
              ? (initialData['winReward'] as num).toInt()
              : 200,
        );

    UnityBridge.instance.pointsBalance.addListener(_updatePointsFromBridge);
    unawaited(UnityBridge.instance.initialize());
    unawaited(AcouraService.requestMicrophonePermission());
    unawaited(AcouraService.syncMicStateOnStartup());

    _loadPlayerData();
    _listenToUserPointsStream();
    _listenToUnityEvents();
    _sendUserDataToUnity();

    // تفعيل اللعبة فوراً
    setState(() {
      _gameStatus = GameStatus.playing;
    });
  }

  void _updatePointsFromBridge() {
    final balance = UnityBridge.instance.pointsBalance.value;
    if (!mounted || balance == null || balance == _playerPoints) return;
    setState(() => _playerPoints = balance);
  }

  void _listenToUserPointsStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _userPointsSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) {
      if (!doc.exists || !mounted) return;
      final rawPoints = doc.data()?['points'];
      if (rawPoints is num) {
        final newPoints = rawPoints.toInt();
        if (newPoints != _playerPoints) {
          setState(() {
            _playerPoints = newPoints;
          });
          UnityBridge.instance.pointsBalance.value = newPoints;
        }
      }
    });
  }

  void _listenToUnityEvents() {
    // 1. الاستماع إلى إخفاقات الغرف أو المود الإداري
    _roomFailedSubscription = UnityBridge.instance.onRoomFailed.listen((data) {
      if (!mounted) return;
      setState(() {
        _gameStatus = GameStatus.error;
        _statusMessage = data['reason']?.toString() ?? 'حدث خطأ في اللعبة';
      });
    });

    // 2. الاستماع لنهاية اللعبة (فوز / خسارة)
    _gameFinishedSubscription =
        UnityBridge.instance.onGameFinished.listen((data) {
      if (!mounted) return;

      final action =
          (data['action'] ?? data['type'] ?? data['result'])?.toString();
      if (action == 'win' || action == 'PlayerWon') {
        _handlePlayerWin();
      } else if (action == 'loss' || action == 'PlayerLost') {
        _handlePlayerLoss();
      } else {
        setState(() {
          _gameStatus = GameStatus.completed;
          _statusMessage = data['result']?.toString() ?? 'انتهت اللعبة';
        });
      }
    });

    // 3. الاستماع لطلب الرجوع
    _backToGamesSubscription =
        UnityBridge.instance.onBackToGamesRequested.listen((_) {
      if (mounted) Navigator.of(context).maybePop();
    });

    // 4. الاستماع لإغلاق Unity Activity
    UnityBridge.instance.onCloseUnity.listen((_) {
      if (mounted) Navigator.of(context).maybePop();
    });

    // 4. الاستماع لأي رسالة عامة من Unity
    UnityBridge.instance.registerCallback('setUserData', (_) {
      _sendUserDataToUnity();
    });
  }

  Future<void> _sendUserDataToUnity() async {
    final payload = widget.initialGameData ??
        UnityGameService.instance.buildUserDataPayload(
          userProfile: {
            'name': _playerName,
            'profilePic': _playerPhotoUrl ?? '',
            'points': _playerPoints,
          },
          config: _config,
          currentPointsAfterDeduction: _playerPoints,
        );

    await UnityGameService.instance.sendUserDataToUnity(payload);
  }

  Future<void> _openUnityActivity() async {
    try {
      const platform = MethodChannel('com.royaldoor.unity');
      final result = await platform.invokeMethod('openUnityGame', {
        'gameName': _config.gameName,
        'playerName': _playerName,
        'playerPhotoUrl': _playerPhotoUrl ?? '',
        'playerPoints': _playerPoints,
        'gameId': _config.gameId,
      });
      debugPrint('Unity Activity opened: $result');
    } on PlatformException catch (e) {
      debugPrint('Failed to open Unity Activity: ${e.message}');
      if (mounted) {
        setState(() {
          _gameStatus = GameStatus.error;
          _statusMessage =
              'Unity غير متاح حالياً. Unity Native code يحتاج على إعادة build من Unity Editor.';
        });
      }
    } catch (e) {
      debugPrint('Unexpected error opening Unity: $e');
      if (mounted) {
        setState(() {
          _gameStatus = GameStatus.error;
          _statusMessage = 'حدث خطأ غير متوقع: $e';
        });
      }
    }
  }

  Future<void> _handlePlayerWin() async {
    if (_rewardProcessed || !mounted) return;
    _rewardProcessed = true;

    setState(() {
      _gameStatus = GameStatus.won;
      _statusMessage = 'تهانينا! فزت بـ ${_config.winReward} نقطة 🎉';
    });

    if (_config.gameId != 'royal_snake') {
      final success = await UnityGameService.instance.addWinReward(
        gameId: _config.gameId,
        winReward: _config.winReward,
      );
      if (!success || !mounted) return;
    }

    final balance = UnityBridge.instance.pointsBalance.value;
    if (balance != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث رصيدك إلى $balance نقطة'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _handlePlayerLoss() {
    if (!mounted) return;
    setState(() {
      _gameStatus = GameStatus.lost;
      _statusMessage = 'للأسف، خسرت هذه الجولة 💔 حاول مرة أخرى!';
    });
  }

  Future<void> _loadPlayerData() async {
    final initialData = widget.initialGameData ?? const {};
    final currentUser = FirebaseAuth.instance.currentUser;

    try {
      String playerName = (initialData['name'] as String?) ??
          (initialData['playerName'] as String?) ??
          'اللاعب';
      String? playerPhotoUrl = (initialData['profilePic'] as String?) ??
          (initialData['playerPhotoUrl'] as String?);
      int playerPoints = 0;

      if (initialData['points'] is num) {
        playerPoints = (initialData['points'] as num).toInt();
      } else if (initialData['playerPoints'] is num) {
        playerPoints = (initialData['playerPoints'] as num).toInt();
      }

      if (currentUser != null) {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .get();
        final userData = userDoc.data() ?? {};

        playerName = (userData['name'] ??
                userData['displayName'] ??
                currentUser.displayName ??
                playerName)
            .toString();

        playerPhotoUrl = (userData['profilePic'] ??
                userData['avatarUrl'] ??
                userData['photoUrl'] ??
                currentUser.photoURL ??
                playerPhotoUrl)
            .toString();

        final rawPoints = userData['points'];
        if (rawPoints is num) {
          playerPoints = rawPoints.toInt();
        }
      }

      if (!mounted) return;
      setState(() {
        _playerName = playerName;
        _playerPhotoUrl = (playerPhotoUrl != null && playerPhotoUrl.isNotEmpty)
            ? playerPhotoUrl
            : null;
        _playerPoints = playerPoints;
        _isLoadingProfile = false;
        _gameStatus = GameStatus.playing;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingProfile = false;
        _gameStatus = GameStatus.playing;
      });
    }
  }

  void _startGame() {
    setState(() {
      _gameStatus = GameStatus.playing;
      _statusMessage = null;
    });
  }

  Widget _buildGameContent() {
    switch (_config.gameId) {
      case 'xo_royal':
        return _buildXOGame();
      case 'royal_snake':
        return _buildSnakeGame();
      case 'lara_card':
        return _buildCardGame();
      default:
        return _buildPlaceholderGame();
    }
  }

  Widget _buildXOGame() {
    return XOGameWidget(
      onWin: _handlePlayerWin,
      onLoss: _handlePlayerLoss,
    );
  }

  Widget _buildSnakeGame() {
    return SnakeGameWidget(
      onWin: _handlePlayerWin,
      onLoss: _handlePlayerLoss,
    );
  }

  Widget _buildCardGame() {
    return CardGameWidget(
      onWin: _handlePlayerWin,
      onLoss: _handlePlayerLoss,
    );
  }

  Widget _buildPlaceholderGame() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.sentiment_dissatisfied,
            size: 80,
            color: Colors.white24,
          ),
          SizedBox(height: 20),
          Text(
            'هذه اللعبة قيد التطوير',
            style: TextStyle(
              color: Colors.white60,
              fontSize: 18,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'حاول Royal Snake أو XO Royal',
            style: TextStyle(
              color: Colors.white30,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    // استعادة الوضع العمودي للشاشة عند إغلاق Unity
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);

    UnityBridge.instance.pointsBalance.removeListener(_updatePointsFromBridge);
    UnityBridge.instance.unregisterCallback('setUserData');

    _roomFailedSubscription?.cancel();
    _gameFinishedSubscription?.cancel();
    _backToGamesSubscription?.cancel();
    _userPointsSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasPlayableWidget = const {
      'xo_royal',
      'royal_snake',
      'lara_card',
    }.contains(_config.gameId);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          _config.gameName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(left: 16, right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.amber, width: 1),
            ),
            child: Row(
              children: [
                const Icon(Icons.stars, color: Colors.amber, size: 18),
                const SizedBox(width: 6),
                Text(
                  '$_playerPoints',
                  style: const TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          )
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              children: [
                // 1. بطاقة معلومات اللاعب واللعبة
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _config.themeColor.withValues(alpha: 0.3),
                        Colors.black45,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _config.themeColor.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: Colors.white24,
                        backgroundImage: _playerPhotoUrl != null
                            ? NetworkImage(_playerPhotoUrl!)
                            : null,
                        child: _playerPhotoUrl == null
                            ? const Icon(Icons.person,
                                color: Colors.white, size: 30)
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _playerName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Text(
                                  'الدخول: -${_config.entryCost}',
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  'الفوز: +${_config.winReward}',
                                  style: const TextStyle(
                                    color: Colors.greenAccent,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 2. حالة الرسالة الحالية
                if (_statusMessage != null)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _gameStatus == GameStatus.won
                          ? Colors.green.withValues(alpha: 0.2)
                          : _gameStatus == GameStatus.lost
                              ? Colors.red.withValues(alpha: 0.2)
                              : Colors.blue.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _gameStatus == GameStatus.won
                            ? Colors.green
                            : _gameStatus == GameStatus.lost
                                ? Colors.red
                                : Colors.blue,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _gameStatus == GameStatus.won
                              ? Icons.emoji_events
                              : _gameStatus == GameStatus.lost
                                  ? Icons.sentiment_dissatisfied
                                  : Icons.info,
                          color: _gameStatus == GameStatus.won
                              ? Colors.amber
                              : _gameStatus == GameStatus.lost
                                  ? Colors.redAccent
                                  : Colors.lightBlue,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            _statusMessage!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 20),

                if (hasPlayableWidget) _buildGameContent(),

                // 3. مساحة عرض Unity أو المحاكات التفاعلية
                if (!hasPlayableWidget)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.sports_esports,
                          size: 80,
                          color: _config.themeColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _config.gameName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'المسار: ${_config.bundlePath}',
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        const Divider(color: Colors.white24),
                        const SizedBox(height: 10),
                        const Text(
                          'أدوات التحكم:',
                          style: TextStyle(color: Colors.amber, fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _handlePlayerWin,
                              icon: const Icon(Icons.emoji_events, size: 18),
                              label: const Text('فوز (+${200})'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _handlePlayerLoss,
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text('خسارة (0)'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.redAccent,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 20),

                // 4. زر العودة
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _config.themeColor,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'العودة إلى قائمة الألعاب',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// لعبة XO بسيطة
class XOGameWidget extends StatefulWidget {
  final VoidCallback onWin;
  final VoidCallback onLoss;

  const XOGameWidget({super.key, required this.onWin, required this.onLoss});

  @override
  State<XOGameWidget> createState() => _XOGameWidgetState();
}

class _XOGameWidgetState extends State<XOGameWidget> {
  List<String> board = List.filled(9, '');
  String currentPlayer = 'X';
  bool gameOver = false;
  String winner = '';

  void _onTap(int index) {
    if (board[index] != '' || gameOver) return;

    setState(() {
      board[index] = currentPlayer;
      if (_checkWinner(currentPlayer)) {
        gameOver = true;
        winner = currentPlayer;
        if (currentPlayer == 'X') {
          widget.onWin();
        } else {
          widget.onLoss();
        }
      } else if (!board.contains('')) {
        gameOver = true;
      } else {
        currentPlayer = currentPlayer == 'X' ? 'O' : 'X';
      }
    });
  }

  bool _checkWinner(String player) {
    final lines = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8], // rows
      [0, 3, 6], [1, 4, 7], [2, 5, 8], // cols
      [0, 4, 8], [2, 4, 6], // diagonals
    ];

    for (var line in lines) {
      if (board[line[0]] == player &&
          board[line[1]] == player &&
          board[line[2]] == player) {
        return true;
      }
    }
    return false;
  }

  void _resetGame() {
    setState(() {
      board = List.filled(9, '');
      currentPlayer = 'X';
      gameOver = false;
      winner = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (gameOver)
          Text(
            winner.isNotEmpty ? 'فاز $winner!' : 'تعادل!',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          )
        else
          Text(
            'دور: $currentPlayer',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
        const SizedBox(height: 30),
        GridView.builder(
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 1,
          ),
          itemCount: 9,
          itemBuilder: (context, index) {
            return GestureDetector(
              onTap: () => _onTap(index),
              child: Container(
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: board[index].isEmpty
                      ? Colors.white.withValues(alpha: 0.1)
                      : (board[index] == 'X' ? Colors.blue : Colors.red),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Center(
                  child: Text(
                    board[index],
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 30),
        if (gameOver)
          ElevatedButton(
            onPressed: _resetGame,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
            ),
            child: const Text('لعب مرة أخرى'),
          ),
      ],
    );
  }
}

// لعبة بطاقات بسيطة
class CardGameWidget extends StatefulWidget {
  final VoidCallback onWin;
  final VoidCallback onLoss;

  const CardGameWidget({super.key, required this.onWin, required this.onLoss});

  @override
  State<CardGameWidget> createState() => _CardGameWidgetState();
}

class _CardGameWidgetState extends State<CardGameWidget> {
  int playerCard = 0;
  int computerCard = 0;
  bool gameOver = false;
  String result = '';

  void _playCard() {
    final random = (DateTime.now().millisecond % 13) + 1;
    final computerRandom = (DateTime.now().millisecond * 7 % 13) + 1;

    setState(() {
      playerCard = random;
      computerCard = computerRandom;
      gameOver = true;

      if (playerCard > computerCard) {
        result = 'فزت! 🎉';
        widget.onWin();
      } else if (computerCard > playerCard) {
        result = 'خسرت! 💔';
        widget.onLoss();
      } else {
        result = 'تعادل! 🤝';
      }
    });
  }

  void _resetGame() {
    setState(() {
      playerCard = 0;
      computerCard = 0;
      gameOver = false;
      result = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'اختر بطاقة أعلى من الكمبيوتر',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 40),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Column(
              children: [
                const Text(
                  'أنت',
                  style: TextStyle(color: Colors.amber, fontSize: 18),
                ),
                const SizedBox(height: 10),
                Container(
                  width: 80,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.blue,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white),
                  ),
                  child: Center(
                    child: Text(
                      playerCard > 0 ? playerCard.toString() : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Column(
              children: [
                const Text(
                  'الكمبيوتر',
                  style: TextStyle(color: Colors.red, fontSize: 18),
                ),
                const SizedBox(height: 10),
                Container(
                  width: 80,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white),
                  ),
                  child: Center(
                    child: Text(
                      computerCard > 0 ? computerCard.toString() : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 40),
        if (gameOver)
          Column(
            children: [
              Text(
                result,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _resetGame,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                ),
                child: const Text('لعب مرة أخرى'),
              ),
            ],
          )
        else
          ElevatedButton(
            onPressed: _playCard,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
            ),
            child: const Text(
              'ارسم بطاقة',
              style: TextStyle(fontSize: 20),
            ),
          ),
      ],
    );
  }
}

// لعبة Snake بسيطة
class SnakeGameWidget extends StatefulWidget {
  final VoidCallback onWin;
  final VoidCallback onLoss;

  const SnakeGameWidget({super.key, required this.onWin, required this.onLoss});

  @override
  State<SnakeGameWidget> createState() => _SnakeGameWidgetState();
}

class _SnakeGameWidgetState extends State<SnakeGameWidget> {
  final int boardSize = 15;
  List<List<int>> board = [];
  List<List<int>> snake = [];
  List<int> food = [];
  String direction = 'right';
  bool gameOver = false;
  int score = 0;
  Timer? _gameTimer;

  @override
  void initState() {
    super.initState();
    _initGame();
    _startGameTimer();
  }

  void _startGameTimer() {
    _gameTimer?.cancel();
    _gameTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      _move();
    });
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    super.dispose();
  }

  void _initGame() {
    board = List.generate(boardSize, (i) => List.generate(boardSize, (j) => 0));
    snake = [
      [7, 7],
      [6, 7],
      [5, 7]
    ];
    _spawnFood();
    gameOver = false;
    score = 0;
    direction = 'right';
  }

  void _spawnFood() {
    food = [
      (DateTime.now().millisecond % boardSize),
      (DateTime.now().millisecond * 7 % boardSize)
    ];
  }

  void _move() {
    if (gameOver) return;

    final head = snake.first;
    List<int> newHead;

    switch (direction) {
      case 'up':
        newHead = [head[0] - 1, head[1]];
        break;
      case 'down':
        newHead = [head[0] + 1, head[1]];
        break;
      case 'left':
        newHead = [head[0], head[1] - 1];
        break;
      case 'right':
        newHead = [head[0], head[1] + 1];
        break;
      default:
        newHead = [head[0], head[1] + 1];
    }

    // Check collision with walls
    if (newHead[0] < 0 ||
        newHead[0] >= boardSize ||
        newHead[1] < 0 ||
        newHead[1] >= boardSize) {
      _gameTimer?.cancel();
      setState(() {
        gameOver = true;
        widget.onLoss();
      });
      return;
    }

    // Check collision with self
    for (var segment in snake) {
      if (segment[0] == newHead[0] && segment[1] == newHead[1]) {
        _gameTimer?.cancel();
        setState(() {
          gameOver = true;
          widget.onLoss();
        });
        return;
      }
    }

    setState(() {
      snake.insert(0, newHead);

      // Check if ate food
      if (newHead[0] == food[0] && newHead[1] == food[1]) {
        score += 10;
        if (score >= 100) {
          gameOver = true;
          _gameTimer?.cancel();
          widget.onWin();
        }
        _spawnFood();
      } else {
        snake.removeLast();
      }
    });
  }

  void _changeDirection(String newDirection) {
    if ((direction == 'up' && newDirection == 'down') ||
        (direction == 'down' && newDirection == 'up') ||
        (direction == 'left' && newDirection == 'right') ||
        (direction == 'right' && newDirection == 'left')) {
      return;
    }
    direction = newDirection;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'النقاط: $score',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green),
          ),
          child: GridView.builder(
            shrinkWrap: true,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 15,
              childAspectRatio: 1,
            ),
            itemCount: boardSize * boardSize,
            itemBuilder: (context, index) {
              final row = index ~/ boardSize;
              final col = index % boardSize;
              final isSnake = snake.any((s) => s[0] == row && s[1] == col);
              final isFood = food[0] == row && food[1] == col;

              return Container(
                margin: const EdgeInsets.all(1),
                decoration: BoxDecoration(
                  color: isSnake
                      ? Colors.green
                      : isFood
                          ? Colors.red
                          : Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        if (gameOver)
          Column(
            children: [
              Text(
                score >= 100 ? 'فزت! 🎉' : 'خسرت! 💔',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _initGame();
                  });
                  _startGameTimer();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.black,
                ),
                child: const Text('لعب مرة أخرى'),
              ),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_upward, color: Colors.white),
                onPressed: () => _changeDirection('up'),
              ),
              const SizedBox(width: 40),
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => _changeDirection('left'),
              ),
              const SizedBox(width: 20),
              IconButton(
                icon: const Icon(Icons.arrow_forward, color: Colors.white),
                onPressed: () => _changeDirection('right'),
              ),
              const SizedBox(width: 40),
              IconButton(
                icon: const Icon(Icons.arrow_downward, color: Colors.white),
                onPressed: () => _changeDirection('down'),
              ),
            ],
          ),
      ],
    );
  }
}
