import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../providers/game_provider.dart';
import '../models/game_state.dart';
import '../theme/app_theme.dart';
import '../services/sound_service.dart';
import '../widgets/timer_widget.dart';
import '../widgets/answer_button.dart';
import 'result_screen.dart';
import 'stage_complete_screen.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    // Reset navigation flag when screen is initialized
    _isNavigating = false;
  }

  @override
  void dispose() {
    SoundService.stopAll();
    super.dispose();
  }

  void _navigateIfAllowed(BuildContext context, Widget screen) {
    if (_isNavigating) return;
    _isNavigating = true;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => screen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (_isNavigating) return false;
        final gameProvider = Provider.of<GameProvider>(context, listen: false);
        await gameProvider.endGameWithLoss();
        _navigateIfAllowed(
          context,
          ChangeNotifierProvider.value(
            value: gameProvider,
            child: const ResultScreen(),
          ),
        );
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: AppTheme.goldLight),
            onPressed: () async {
              if (_isNavigating) return;
              final gameProvider =
                  Provider.of<GameProvider>(context, listen: false);
              await gameProvider.endGameWithLoss();
              _navigateIfAllowed(
                context,
                ChangeNotifierProvider.value(
                  value: gameProvider,
                  child: const ResultScreen(),
                ),
              );
            },
          ),
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.primaryNavy,
                AppTheme.primaryDark,
              ],
            ),
          ),
          child: SafeArea(
            child: Consumer<GameProvider>(
              builder: (context, gameProvider, child) {
                final state = gameProvider.state;

                // Check if game is over
                if (state.status == GameStatus.gameOver ||
                    state.status == GameStatus.winner) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!_isNavigating && mounted) {
                      _navigateIfAllowed(
                        context,
                        ChangeNotifierProvider.value(
                          value:
                              Provider.of<GameProvider>(context, listen: false),
                          child: const ResultScreen(),
                        ),
                      );
                    }
                  });
                }

                // Check if stage is complete
                if (state.status == GameStatus.stageComplete) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!_isNavigating && mounted) {
                      _navigateIfAllowed(
                        context,
                        ChangeNotifierProvider.value(
                          value:
                              Provider.of<GameProvider>(context, listen: false),
                          child: const StageCompleteScreen(),
                        ),
                      );
                    }
                  });
                }

                return SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        _buildHeader(state),
                        const SizedBox(height: 16),
                        _buildStageProgress(state),
                        const SizedBox(height: 24),
                        _buildQuestionCard(state),
                        const SizedBox(height: 32),
                        _buildTimer(gameProvider),
                        const SizedBox(height: 20),
                        _buildLifelines(state, gameProvider),
                        const SizedBox(height: 32),
                        _buildAnswerButtons(state, gameProvider),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(GameState state) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.goldAccent.withValues(alpha: 0.3),
                blurRadius: 15,
                spreadRadius: 1,
                offset: const Offset(-2, -2),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 12,
                spreadRadius: 2,
                offset: const Offset(3, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              _buildBalanceItem('🍎', state.playerBalance.points),
              const SizedBox(width: 12),
              _buildBalanceItem('🪙', state.playerBalance.stars),
            ],
          ),
        ),
        Text(
          'المرحلة ${state.currentStage}',
          style: const TextStyle(
            color: AppTheme.textWhite,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(
                color: AppTheme.goldAccent,
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
        Text(
          '${state.currentQuestionInStage}/10',
          style: const TextStyle(
            color: AppTheme.silverAccent,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(
                color: Colors.black,
                blurRadius: 6,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBalanceItem(String icon, int balance) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(icon, style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 6),
        Text(
          '$balance',
          style: const TextStyle(
            color: AppTheme.goldLight,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(
                color: AppTheme.goldAccent,
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStageProgress(GameState state) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'المرحلة ${state.currentStage}',
              style: const TextStyle(
                color: AppTheme.goldLight,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                shadows: [
                  Shadow(
                    color: AppTheme.goldAccent,
                    blurRadius: 10,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
            Text(
              'السؤال ${state.currentQuestionInStage}/${GameState.questionsPerStage}',
              style: const TextStyle(
                color: AppTheme.textWhite,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                shadows: [
                  Shadow(
                    color: Colors.black,
                    blurRadius: 8,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 12,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.primaryDark.withValues(alpha: 0.8),
                AppTheme.primaryDark.withValues(alpha: 0.6),
              ],
            ),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 8,
                spreadRadius: 2,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: state.currentQuestionInStage / GameState.questionsPerStage,
              backgroundColor: Colors.transparent,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppTheme.goldAccent,
              ),
              minHeight: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionCard(GameState state) {
    final question = state.currentQuestion;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 120),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.secondaryNavy.withValues(alpha: 0.98),
            AppTheme.secondaryNavy.withValues(alpha: 0.90),
            AppTheme.primaryNavy.withValues(alpha: 0.85),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
            color: AppTheme.goldAccent.withValues(alpha: 0.8), width: 2.5),
        boxShadow: [
          // 3D depth effect - top highlight
          BoxShadow(
            color: AppTheme.goldAccent.withValues(alpha: 0.3),
            blurRadius: 30,
            spreadRadius: 2,
            offset: const Offset(-4, -4),
          ),
          // 3D depth effect - bottom shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 20,
            spreadRadius: 4,
            offset: const Offset(6, 8),
          ),
          // Golden glow
          BoxShadow(
            color: AppTheme.goldAccent.withValues(alpha: 0.2),
            blurRadius: 45,
            spreadRadius: 6,
            offset: const Offset(0, 0),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Inner 3D effect - top highlight
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.goldAccent.withValues(alpha: 0.0),
                    AppTheme.goldAccent.withValues(alpha: 0.6),
                    AppTheme.goldAccent.withValues(alpha: 0.0),
                  ],
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
              ),
            ),
          ),
          // Inner 3D effect - bottom shadow
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.0),
                    Colors.black.withValues(alpha: 0.4),
                    Colors.black.withValues(alpha: 0.0),
                  ],
                ),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
              ),
            ),
          ),
          // Question text
          Center(
            child: Text(
              question.question,
              style: const TextStyle(
                color: AppTheme.textWhite,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                height: 1.5,
                shadows: [
                  // 3D text effect
                  Shadow(
                    color: AppTheme.goldAccent,
                    blurRadius: 15,
                    offset: Offset(0, 2),
                  ),
                  Shadow(
                    color: Colors.black,
                    blurRadius: 8,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              maxLines: null,
              overflow: TextOverflow.visible,
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 500.ms).scale();
  }

  Widget _buildTimer(GameProvider gameProvider) {
    return TimerWidget(
      remainingTime: gameProvider.state.remainingTime,
      totalTime: GameState.questionTime,
    );
  }

  Widget _buildAnswerButtons(GameState state, GameProvider gameProvider) {
    final question = state.currentQuestion;

    // Only disable if showing result or game is not playing
    final canInteract =
        state.status == GameStatus.playing && !state.showingAnswerResult;

    return Center(
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 2.2,
        children: List.generate(question.answers.length, (index) {
          final canTap = canInteract &&
              !state.removedAnswers.contains(index) &&
              state.selectedAnswer == null;
          return AnswerButton(
            answer: question.answers[index],
            index: index,
            isSelected: state.selectedAnswer == index,
            isCorrect:
                state.isAnswerCorrect == true && state.selectedAnswer == index,
            isWrong:
                state.isAnswerCorrect == false && state.selectedAnswer == index,
            isRemoved: state.removedAnswers.contains(index),
            showingResult: state.showingAnswerResult,
            isAnswerSelected: state.isAnswerSelected,
            onTap: canTap
                ? () {
                    SoundService.playMicSound();
                    gameProvider.selectAnswer(index);
                  }
                : () {},
          );
        }),
      ),
    );
  }

  Widget _buildLifelines(GameState state, GameProvider gameProvider) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildSmallLifelineButton(
          Icons.remove_circle_outline,
          'حذف إجابتين',
          state.fiftyFiftyUsed,
          state.canAffordLifeline,
          () async {
            if (state.fiftyFiftyUsed) return;
            if (await _confirmLifeline(state, 'حذف إجابتين')) {
              SoundService.playLifelineSound();
              await gameProvider.useFiftyFifty();
              if (mounted && !gameProvider.state.fiftyFiftyUsed) {
                _showLifelineError(gameProvider.state);
              }
            }
          },
        ),
        const SizedBox(width: 20),
        _buildSmallLifelineButton(
          Icons.refresh,
          'تغيير السؤال',
          state.changeQuestionUsed,
          state.canAffordLifeline,
          () async {
            if (state.changeQuestionUsed) return;
            if (await _confirmLifeline(state, 'تغيير السؤال')) {
              SoundService.playLifelineSound();
              await gameProvider.useChangeQuestion();
              if (mounted && !gameProvider.state.changeQuestionUsed) {
                _showLifelineError(gameProvider.state);
              }
            }
          },
        ),
      ],
    );
  }

  Future<bool> _confirmLifeline(GameState state, String title) async {
    final currency =
        state.selectedCurrency == CurrencyType.points ? 'نقطة' : 'نجمة';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.secondaryNavy,
        title: Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textWhite)),
        content: Text(
          'سيتم خصم ${state.lifelineCost} $currency. هل تريد المتابعة؟',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.silverAccent, height: 1.5),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('موافق'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  void _showLifelineError(GameState state) {
    final currency =
        state.selectedCurrency == CurrencyType.points ? 'النقاط' : 'النجوم';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تعذر استخدام المساعدة. تحتاج ${state.lifelineCost} من $currency.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildSmallLifelineButton(
    IconData icon,
    String label,
    bool isUsed,
    bool canAfford,
    VoidCallback onTap,
  ) {
    final isActive = !isUsed && canAfford;

    return GestureDetector(
      onTap: isActive ? onTap : null,
      child: Container(
        width: 140,
        height: 54,
        decoration: BoxDecoration(
          gradient: isActive
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.secondaryNavy.withValues(alpha: 0.95),
                    AppTheme.secondaryNavy.withValues(alpha: 0.85),
                    AppTheme.primaryNavy.withValues(alpha: 0.75),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                )
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.secondaryNavy.withValues(alpha: 0.4),
                    AppTheme.secondaryNavy.withValues(alpha: 0.3),
                    AppTheme.primaryNavy.withValues(alpha: 0.2),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive
                ? AppTheme.goldAccent
                : AppTheme.silverAccent.withValues(alpha: 0.3),
            width: 2.5,
          ),
          boxShadow: isActive
              ? [
                  // 3D depth effect - top highlight
                  BoxShadow(
                    color: AppTheme.goldAccent.withValues(alpha: 0.4),
                    blurRadius: 18,
                    spreadRadius: 1,
                    offset: const Offset(-3, -3),
                  ),
                  // 3D depth effect - bottom shadow
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 14,
                    spreadRadius: 3,
                    offset: const Offset(4, 5),
                  ),
                  // Glow effect
                  BoxShadow(
                    color: AppTheme.goldAccent.withValues(alpha: 0.2),
                    blurRadius: 28,
                    spreadRadius: 4,
                    offset: const Offset(0, 0),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 10,
                    spreadRadius: 2,
                    offset: const Offset(2, 3),
                  ),
                ],
        ),
        child: Stack(
          children: [
            // Inner 3D effect - top highlight
            if (isActive)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppTheme.goldAccent.withValues(alpha: 0.0),
                        AppTheme.goldAccent.withValues(alpha: 0.5),
                        AppTheme.goldAccent.withValues(alpha: 0.0),
                      ],
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(14),
                      topRight: Radius.circular(14),
                    ),
                  ),
                ),
              ),
            // Inner 3D effect - bottom shadow
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.0),
                      Colors.black.withValues(alpha: 0.3),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(14),
                    bottomRight: Radius.circular(14),
                  ),
                ),
              ),
            ),
            // Button content
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  color: isActive
                      ? AppTheme.goldAccent
                      : AppTheme.silverAccent.withValues(alpha: 0.5),
                  size: 22,
                  shadows: isActive
                      ? [
                          const Shadow(
                            color: AppTheme.goldAccent,
                            blurRadius: 10,
                            offset: Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(
                    color: isActive
                        ? AppTheme.textWhite
                        : AppTheme.textWhite.withValues(alpha: 0.5),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    shadows: isActive
                        ? [
                            const Shadow(
                              color: AppTheme.goldAccent,
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : [],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
