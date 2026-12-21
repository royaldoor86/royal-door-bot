import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:confetti/confetti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../royal_quest/theme/app_theme.dart';
import '../royal_quest/providers/game_provider.dart';
import 'royal_xo_provider.dart';
import 'royal_xo_board.dart';
import 'royal_xo_result.dart';
import 'royal_xo_intro.dart';
import 'royal_xo_mode_selection.dart';
import 'royal_xo_sound_service.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class RoyalXoScreen extends StatefulWidget {
  const RoyalXoScreen({super.key});

  @override
  State<RoyalXoScreen> createState() => _RoyalXoScreenState();
}

class _RoyalXoScreenState extends State<RoyalXoScreen> {
  bool _showIntro = false; // Skip intro since we have mode selection
  late ConfettiController _confettiController;
  final RoyalXoSoundService _soundService = RoyalXoSoundService();
  bool _isCreatingRoom = false;
  bool _confettiPlayedForCurrentWin = false;

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(duration: const Duration(seconds: 3));
    _soundService.playBackground();
  }

  @override
  void dispose() {
    _confettiController.dispose();
    _soundService.stopBackground();
    _soundService.resetBackgroundState();
    super.dispose();
  }

  void _shareRoomCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ رمز الغرفة! 📋'), backgroundColor: AppTheme.goldAccent),
    );
  }

  void _onIntroComplete() {
    setState(() {
      _showIntro = false;
    });
  }

  List<bool> _getWinningCells(RoyalXoProvider provider) {
    List<bool> winningCells = List.filled(9, false);
    
    if (provider.status != GameStatus.won) return winningCells;
    
    String winner = provider.winner!;
    List<String> board = provider.board;
    
    const winningCombinations = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8], // Rows
      [0, 3, 6], [1, 4, 7], [2, 5, 8], // Cols
      [0, 4, 8], [2, 4, 6]             // Diagonals
    ];

    for (var combo in winningCombinations) {
      if (board[combo[0]] == winner &&
          board[combo[1]] == winner &&
          board[combo[2]] == winner) {
        winningCells[combo[0]] = true;
        winningCells[combo[1]] = true;
        winningCells[combo[2]] = true;
        break;
      }
    }
    
    return winningCells;
  }

  @override
  Widget build(BuildContext context) {
    if (_showIntro) {
      return RoyalXoIntro(onIntroComplete: _onIntroComplete);
    }

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 600;
          
          return Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppTheme.primaryNavy, AppTheme.primaryDark],
              ),
            ),
            child: SafeArea(
              child: Consumer<RoyalXoProvider>(
                builder: (context, provider, child) {
                  if (provider.status == GameStatus.waiting && provider.mode == GameMode.online) {
                    return _buildWaitingScreen(context, provider);
                  }

                  final winningCells = _getWinningCells(provider);
                  if (provider.status == GameStatus.won) {
                    if (!_confettiPlayedForCurrentWin) {
                      _confettiPlayedForCurrentWin = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _confettiController.play();
                      });
                    }
                  } else {
                    _confettiPlayedForCurrentWin = false;
                  }

                  return Stack(
                    children: [
                      isWide 
                          ? _buildWideLayout(context, provider, winningCells, constraints)
                          : _buildNarrowLayout(context, provider, winningCells),
                      
                      // Result Overlay (Only if not playing)
                      if (provider.status != GameStatus.playing && provider.status != GameStatus.waiting)
                        RoyalXoResult(
                          onPlayAgain: () {
                            _confettiController.stop();
                            provider.resetGame();
                          },
                          onExit: () {
                            _confettiController.stop();
                            Navigator.pop(context);
                          },
                          provider: provider,
                        ),
                      Align(
                        alignment: Alignment.topCenter,
                        child: ConfettiWidget(
                          confettiController: _confettiController,
                          blastDirectionality: BlastDirectionality.explosive,
                          shouldLoop: false,
                          numberOfParticles: 36,
                          gravity: 0.22,
                          emissionFrequency: 0.08,
                          colors: const [
                            AppTheme.goldAccent,
                            Colors.white,
                            Colors.redAccent,
                            Colors.blueAccent,
                            Colors.greenAccent,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        }
      ),
    );
  }

  Widget _buildNarrowLayout(BuildContext context, RoyalXoProvider provider, List<bool> winningCells) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildCurrencyBar(context),
              const SizedBox(height: 10),
              _buildAppBar(context, provider),
              const SizedBox(height: 10),
              _buildScoreBoard(provider),
              const SizedBox(height: 12),
              _buildGameArea(provider, winningCells),
              const SizedBox(height: 12),
              _buildGameStatus(provider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideLayout(BuildContext context, RoyalXoProvider provider, List<bool> winningCells, BoxConstraints constraints) {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Column(
            children: [
              _buildCurrencyBar(context),
              const SizedBox(height: 20),
              _buildAppBar(context, provider),
              const Spacer(),
              _buildScoreBoard(provider),
              const Spacer(),
              _buildGameStatus(provider),
              const SizedBox(height: 20),
            ],
          ),
        ),
        const VerticalDivider(color: Colors.white10),
        Expanded(
          flex: 3,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxHeight * 0.8,
                maxHeight: constraints.maxHeight * 0.8,
              ),
              child: _buildGameArea(provider, winningCells),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGameArea(RoyalXoProvider provider, List<bool> winningCells) {
    return AspectRatio(
      aspectRatio: 1,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: RoyalXoBoard(
          board: provider.board,
          winningCells: winningCells,
          onCellTap: (row, col) {
            // السماح بالنقر في وضع الأونلاين إذا كان دور اللاعب
            bool isMyTurn = provider.mode == GameMode.online 
                ? provider.currentPlayer == provider.myPlayerSymbol 
                : !provider.isAIPlaying;
            
            if (provider.status == GameStatus.playing && isMyTurn) {
              _soundService.playClick();
              provider.makeMove(row, col);
            }
          },
          isEnabled: provider.status == GameStatus.playing && 
                     (provider.mode == GameMode.online 
                         ? provider.currentPlayer == provider.myPlayerSymbol 
                         : !provider.isAIPlaying),
        ),
      ),
    );
  }

  void _handleGameEnd(RoyalXoProvider provider) async {
    if (provider.status == GameStatus.won || provider.status == GameStatus.draw) {
      // Logic handled in RoyalXoResult
    }
  }

  Widget _buildGameStatus(RoyalXoProvider provider) {
    // Handling the "Play Again" logic with fee deduction
    if (provider.status == GameStatus.won || provider.status == GameStatus.draw) {
      return ElevatedButton(
        onPressed: () async {
          _soundService.playClick();
          _confettiController.stop();

          // If it was a win or loss, deduct fee again before resetting
          // Draw is free replay
          if (provider.status == GameStatus.won) {
            final success = await provider.payEntryPoints();
            if (!success) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('لا تملك رصيداً كافياً لإعادة اللعب!'), backgroundColor: Colors.red),
                );
              }
              return;
            }
          }
          
          provider.resetGame();
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.goldAccent,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          elevation: 8,
        ),
        child: const Text('إعادة اللعب الملكي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      ).animate().shimmer(duration: 2.seconds);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black38,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.goldAccent.withValues(alpha: 0.3)),
      ),
      child: Text(
        provider.currentPlayer == provider.myPlayerSymbol || (provider.mode == GameMode.singlePlayer && provider.currentPlayer == 'X')
            ? 'دورك الآن ⚡'
            : 'انتظر دور الخصم...',
        style: const TextStyle(color: AppTheme.goldLight, fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildCurrencyBar(BuildContext context) {
    return const SizedBox.shrink();
  }

  Widget _buildCurrencyItem(String icon, String value, String label) {
    return const SizedBox.shrink();
  }

  Widget _buildWaitingScreen(BuildContext context, RoyalXoProvider provider) {
    final user = FirebaseAuth.instance.currentUser;
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 3D Radar Design
              Stack(
                alignment: Alignment.center,
                children: [
                  // Outer Animated Rings
                  for (int i = 1; i <= 3; i++)
                    Container(
                      width: 120.0 * i,
                      height: 120.0 * i,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.goldAccent.withValues(alpha: 0.1 * (4 - i)), width: 1.5),
                      ),
                    ).animate(onPlay: (controller) => controller.repeat()).scale(
                          begin: const Offset(0.8, 0.8),
                          end: const Offset(1.2, 1.2),
                          duration: (1000 * i).ms,
                          curve: Curves.easeInOut,
                        ).fadeOut(),
                  
                  // Scanning Line with Depth
                  Transform(
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateX(0.2),
                    alignment: Alignment.center,
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          center: Alignment.center,
                          colors: [
                            AppTheme.goldAccent.withValues(alpha: 0.5),
                            Colors.transparent,
                          ],
                          stops: const [0.1, 0.3],
                        ),
                      ),
                    ),
                  ).animate(onPlay: (c) => c.repeat()).rotate(duration: 1.5.seconds),

                  // Center 3D-like Glow
                  Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: AppTheme.goldAccent.withValues(alpha: 0.2), blurRadius: 30, spreadRadius: 10),
                      ],
                    ),
                  ),

                  // User Current Profile Photo with Golden Ring
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppTheme.goldAccent, width: 3),
                      boxShadow: [
                        BoxShadow(color: Colors.black54, blurRadius: 10, offset: const Offset(0, 5)),
                      ],
                    ),
                    child: ClipOval(
                      child: user?.photoURL != null
                          ? SmartCachedImage(imageUrl: user!.photoURL!, fit: BoxFit.cover)
                          : Image.asset('assets/images/default_avatar.png', fit: BoxFit.cover),
                    ),
                  ).animate().shimmer(duration: 2.seconds, color: Colors.white12),
                ],
              ),
              
              const SizedBox(height: 50),
              
              Text(
                'نظام البحث الملكي العالمي',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.goldLight,
                  letterSpacing: 1.2,
                  shadows: [Shadow(color: AppTheme.goldAccent.withValues(alpha: 0.5), blurRadius: 10)],
                ),
              ).animate().fadeIn(),
              
              const SizedBox(height: 12),
              
              Text(
                'جاري البحث عن خصم ملكي...',
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.silverAccent,
                  fontStyle: FontStyle.italic,
                ),
              ).animate(onPlay: (controller) => controller.repeat(reverse: true)).fadeIn(duration: 1.seconds),
              
              const SizedBox(height: 40),
              
              if (provider.roomId != null) ...[
                 Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.secondaryNavy.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.goldAccent, width: 2),
                    boxShadow: [
                      BoxShadow(color: AppTheme.goldAccent.withValues(alpha: 0.2), blurRadius: 15),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text('رمز الغرفة الخاصة', style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.share, color: AppTheme.goldAccent),
                            onPressed: () => _shareRoomCode(provider.roomId!),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                provider.roomId!,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.goldLight,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ).animate().slideY(begin: 0.2),
              ],
              
              const SizedBox(height: 50),
              
              ElevatedButton(
                onPressed: () {
                  _soundService.playClick();
                  provider.leaveOnlineRoom();
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.withValues(alpha: 0.2),
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                ),
                child: const Text('إلغاء البحث', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context, RoyalXoProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: AppTheme.goldLight),
            onPressed: () {
              _soundService.playClick();
              if (provider.mode == GameMode.online) {
                provider.leaveOnlineRoom();
              }
              Navigator.pop(context);
            },
          ),
          Text(
            'Royal XO',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppTheme.goldLight,
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _soundService.isMuted ? Icons.volume_off : Icons.volume_up,
                  color: AppTheme.goldLight,
                ),
                onPressed: () {
                  setState(() {
                    _soundService.toggleMute();
                  });
                },
              ),
              IconButton(
                icon: const Icon(Icons.refresh, color: AppTheme.goldLight),
                onPressed: () {
                  _soundService.playClick();
                  provider.resetGame();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScoreBoard(RoyalXoProvider provider) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppTheme.secondaryNavy.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.goldAccent.withValues(alpha: 0.3), width: 2),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 15, offset: const Offset(0, 5)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Flexible(
            child: _buildPlayerProfile(
              provider.playerXName,
              provider.playerXPhoto,
              provider.playerXScore,
              provider.currentPlayer == 'X',
              'X',
              Colors.blue,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'VS',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.goldAccent,
                    shadows: [Shadow(color: AppTheme.goldAccent.withValues(alpha: 0.5), blurRadius: 10)],
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${provider.entryCost} ${provider.currency == 'points' ? '🍎' : '🪙'}',
                    style: const TextStyle(color: AppTheme.goldLight, fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: _buildPlayerProfile(
              provider.playerOName,
              provider.playerOPhoto,
              provider.playerOScore,
              provider.currentPlayer == 'O',
              'O',
              Colors.purple,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerProfile(String name, String? photo, int score, bool isTurn, String symbol, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            // Turn Indicator Glow
            if (isTurn)
              Container(
                width: 55,
                height: 55,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 15, spreadRadius: 3),
                  ],
                ),
              ),
            
            // Avatar
            Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: isTurn ? color : Colors.white24, width: 2),
              ),
              child: ClipOval(
                child: photo != null && photo.isNotEmpty
                    ? SmartNetworkImage(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _defaultAvatar(symbol))
                    : _defaultAvatar(symbol),
              ),
            ),
            
            // Score Badge
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: AppTheme.goldAccent,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.primaryNavy, width: 1),
                ),
                child: Text(
                  score.toString(),
                  style: const TextStyle(color: Colors.black, fontSize: 8, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Flexible(
          child: Text(
            name,
            style: TextStyle(
              color: isTurn ? Colors.white : Colors.white70,
              fontSize: 10,
              fontWeight: isTurn ? FontWeight.bold : FontWeight.normal,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          symbol,
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
        ),
      ],
    );
  }

  Widget _defaultAvatar(String symbol) {
    return Container(
      color: AppTheme.secondaryNavy,
      child: Center(
        child: Text(
          symbol,
          style: const TextStyle(color: Colors.white24, fontSize: 24, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildPlayerScore(String name, int score, bool isTurn, Color color) {
    return Column(
      children: [
        Text(
          name,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
            shadows: [
              Shadow(
                color: color,
                blurRadius: 10,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: isTurn ? color.withValues(alpha: 0.3) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isTurn ? color : AppTheme.goldAccent.withValues(alpha: 0.3),
              width: isTurn ? 2 : 1,
            ),
          ),
          child: Text(
            score.toString(),
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: AppTheme.goldLight,
              shadows: [
                Shadow(
                  color: AppTheme.goldAccent,
                  blurRadius: 15,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildControlButtons(BuildContext context, RoyalXoProvider provider) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildControlButton(
          context,
          'إعادة',
          Icons.refresh,
          () {
            provider.resetGame();
          },
        ),
        _buildControlButton(
          context,
          'تهديد',
          Icons.delete_outline,
          () {
            provider.resetScores();
          },
        ),
      ],
    );
  }

  Widget _buildControlButton(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onPressed,
  ) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.secondaryNavy.withValues(alpha: 0.9),
            AppTheme.secondaryNavy.withValues(alpha: 0.7),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.goldAccent.withValues(alpha: 0.5),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.goldAccent.withValues(alpha: 0.2),
            blurRadius: 15,
            spreadRadius: 3,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: AppTheme.goldLight,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppTheme.goldLight,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showModeDialog(BuildContext context, RoyalXoProvider provider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.primaryNavy,
        title: const Text(
          'اختر وضع اللعب',
          style: TextStyle(color: AppTheme.goldLight),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text(
                'لاعب واحد',
                style: TextStyle(color: AppTheme.textWhite),
              ),
              subtitle: const Text(
                'ضد الذكاء الاصطناعي',
                style: TextStyle(color: AppTheme.silverAccent),
              ),
              leading: const Icon(Icons.person, color: AppTheme.goldAccent),
              onTap: () {
                provider.startGame(GameMode.singlePlayer);
                Navigator.pop(context);
              },
            ),
            ListTile(
              title: const Text(
                'لاعبين (على نفس الجهاز)',
                style: TextStyle(color: AppTheme.textWhite),
              ),
              subtitle: const Text(
                'X ضد O',
                style: TextStyle(color: AppTheme.silverAccent),
              ),
              leading: const Icon(Icons.people, color: AppTheme.goldAccent),
              onTap: () {
                provider.startGame(GameMode.multiplayer);
                Navigator.pop(context);
              },
            ),
            ListTile(
              title: const Text(
                'أونلاين',
                style: TextStyle(color: AppTheme.textWhite),
              ),
              subtitle: const Text(
                'العب مع أصدقائك',
                style: TextStyle(color: AppTheme.silverAccent),
              ),
              leading: const Icon(Icons.cloud, color: AppTheme.goldAccent),
              onTap: () {
                Navigator.pop(context);
                _showOnlineDialog(context, provider);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showOnlineDialog(BuildContext context, RoyalXoProvider provider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.primaryNavy,
        title: const Text(
          'اللعب الأونلاين',
          style: TextStyle(color: AppTheme.goldLight),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text(
                'إنشاء غرفة',
                style: TextStyle(color: AppTheme.textWhite),
              ),
              subtitle: const Text(
                'انتظر لاعب للانضمام',
                style: TextStyle(color: AppTheme.silverAccent),
              ),
              leading: const Icon(Icons.add_circle, color: AppTheme.goldAccent),
              onTap: () async {
                if (_isCreatingRoom) return;
                setState(() {
                  _isCreatingRoom = true;
                });
                
                final success = await provider.createOnlineRoom();
                
                setState(() {
                  _isCreatingRoom = false;
                });
                
                if (success) {
                  Navigator.pop(context);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('فشل إنشاء الغرفة، حاول مرة أخرى'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              trailing: _isCreatingRoom
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(AppTheme.goldAccent),
                      ),
                    )
                  : null,
            ),
            ListTile(
              title: const Text(
                'الانضمام لغرفة',
                style: TextStyle(color: AppTheme.textWhite),
              ),
              subtitle: const Text(
                'أدخل رمز الغرفة',
                style: TextStyle(color: AppTheme.silverAccent),
              ),
              leading: const Icon(Icons.login, color: AppTheme.goldAccent),
              onTap: () {
                Navigator.pop(context);
                _showJoinRoomDialog(context, provider);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showJoinRoomDialog(BuildContext context, RoyalXoProvider provider) {
    final roomController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.primaryNavy,
        title: const Text(
          'أدخل رمز الغرفة',
          style: TextStyle(color: AppTheme.goldLight),
        ),
        content: TextField(
          controller: roomController,
          style: const TextStyle(color: AppTheme.textWhite),
          decoration: InputDecoration(
            hintText: 'رمز الغرفة',
            hintStyle: const TextStyle(color: AppTheme.silverAccent),
            filled: true,
            fillColor: AppTheme.secondaryNavy.withValues(alpha: 0.5),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إلغاء',
              style: TextStyle(color: AppTheme.silverAccent),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final roomId = roomController.text.trim();
              if (roomId.isNotEmpty) {
                final success = await provider.joinOnlineRoom(roomId);
                if (success) {
                  if (context.mounted) {
                    Navigator.pop(context);
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.goldAccent,
            ),
            child: const Text(
              'انضمام',
              style: TextStyle(color: AppTheme.primaryDark),
            ),
          ),
        ],
      ),
    );
  }
}
