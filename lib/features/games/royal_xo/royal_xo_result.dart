import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../royal_quest/theme/app_theme.dart';
import '../royal_quest/providers/game_provider.dart';
import 'royal_xo_provider.dart';
import 'royal_xo_sound_service.dart';

class RoyalXoResult extends StatefulWidget {
  final VoidCallback onPlayAgain;
  final VoidCallback onExit;
  final RoyalXoProvider provider;

  const RoyalXoResult({
    super.key,
    required this.onPlayAgain,
    required this.onExit,
    required this.provider,
  });

  @override
  State<RoyalXoResult> createState() => _RoyalXoResultState();
}

class _RoyalXoResultState extends State<RoyalXoResult> {
  final RoyalXoSoundService _soundService = RoyalXoSoundService();

  @override
  void initState() {
    super.initState();
    // Play sound based on result
    if (widget.provider.status == GameStatus.won) {
      if (widget.provider.winner == widget.provider.myPlayerSymbol) {
        _soundService.playWin();
      } else {
        _soundService.playLose();
      }
    } else if (widget.provider.status == GameStatus.draw) {
      _soundService.playLose();
    }
  }

  @override
  void dispose() {
    _soundService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.provider.status == GameStatus.playing) {
      return const SizedBox();
    }

    String title;
    String message;
    Color winnerColor;
    IconData icon;
    bool isWinner = false;
    bool isDraw = false;

    if (widget.provider.status == GameStatus.won) {
      if (widget.provider.winner == 'X') {
        title = 'فوز ${widget.provider.playerXName}!';
        message = 'مبروك على الفوز!';
        winnerColor = Colors.blue;
        icon = Icons.emoji_events;
        isWinner = widget.provider.myPlayerSymbol == 'X';
      } else {
        title = 'فوز ${widget.provider.playerOName}!';
        message = widget.provider.mode == GameMode.singlePlayer 
            ? 'فاز الذكاء الاصطناعي!' 
            : 'مبروك على الفوز!';
        winnerColor = Colors.purple;
        icon = Icons.emoji_events;
        isWinner = widget.provider.myPlayerSymbol == 'O';
      }
    } else {
      title = 'تعادل!';
      message = 'مباراة متقاربة!';
      winnerColor = AppTheme.silverAccent;
      icon = Icons.handshake;
      isDraw = true;
    }

    // إذا خسر اللاعب، عرض إيموجي حزين
    if (!isWinner && !isDraw) {
      icon = Icons.sentiment_very_dissatisfied;
      message = 'حظ أوفر المرة القادمة 😢';
    }

    return Scaffold(
      backgroundColor: Colors.black54,
      body: Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double modalWidth = constraints.maxWidth * 0.85;
            
            return Container(
              width: modalWidth,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.primaryNavy.withValues(alpha: 0.98),
                    AppTheme.primaryDark.withValues(alpha: 0.98),
                  ],
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: AppTheme.goldAccent, width: 3),
                boxShadow: [
                  BoxShadow(color: AppTheme.goldAccent.withValues(alpha: 0.3), blurRadius: 40),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 70, color: isWinner ? winnerColor : Colors.redAccent),
                    const SizedBox(height: 20),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isWinner ? winnerColor : Colors.redAccent,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(message, style: const TextStyle(fontSize: 16, color: Colors.white70), textAlign: TextAlign.center),
                    
                    if (isWinner && widget.provider.hasPaid) ...[
                      const SizedBox(height: 20),
                      _buildWinningsArea(),
                    ],
                    
                    const SizedBox(height: 30),
                    Row(
                      children: [
                        Expanded(
                          child: _buildButton(
                            context,
                            'لعب مجدداً',
                            AppTheme.goldAccent,
                            Colors.black,
                            () async {
                              // If win or loss, deduct fee before playing again
                              if (widget.provider.status == GameStatus.won) {
                                final success = await widget.provider.payEntryPoints();
                                if (!success) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('رصيدك غير كافٍ للإعادة'), backgroundColor: Colors.red),
                                    );
                                  }
                                  return;
                                }
                              }
                              widget.onPlayAgain();
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildButton(
                            context,
                            'خروج',
                            AppTheme.secondaryNavy,
                            Colors.white,
                            widget.onExit,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }
        ),
      ),
    );
  }

  Widget _buildWinningsArea() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.goldAccent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppTheme.goldAccent.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.provider.currency == 'points' ? '🍎' : '🪙', style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Text(
            'هدية الفوز: +${widget.provider.rewardAmount}',
            style: const TextStyle(color: AppTheme.goldLight, fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildButton(BuildContext context, String text, Color bg, Color textCol, VoidCallback onTap) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: textCol,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        elevation: 5,
      ),
      child: FittedBox(
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
    );
  }
}
