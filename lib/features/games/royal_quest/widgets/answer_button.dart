import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';

class AnswerButton extends StatelessWidget {
  final String answer;
  final int index;
  final bool isRemoved;
  final bool isSelected;
  final bool isCorrect;
  final bool isWrong;
  final bool showingResult;
  final bool isAnswerSelected;
  final VoidCallback onTap;

  const AnswerButton({
    super.key,
    required this.answer,
    required this.index,
    required this.isRemoved,
    required this.isSelected,
    required this.isCorrect,
    required this.isWrong,
    required this.showingResult,
    required this.isAnswerSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (isRemoved) {
      return const SizedBox.shrink();
    }

    Color backgroundColor;
    Color borderColor;
    Color textColor;
    Color glowColor;
    Color shadowColor;

    if (showingResult) {
      // Show result colors (green for correct, red for wrong)
      if (isCorrect) {
        backgroundColor = AppTheme.correctGreen.withValues(alpha: 0.6);
        borderColor = AppTheme.correctGreen;
        textColor = AppTheme.textWhite;
        glowColor = AppTheme.correctGreen;
        shadowColor = AppTheme.correctGreen;
      } else if (isWrong) {
        backgroundColor = AppTheme.wrongRed.withValues(alpha: 0.6);
        borderColor = AppTheme.wrongRed;
        textColor = AppTheme.textWhite;
        glowColor = AppTheme.wrongRed;
        shadowColor = AppTheme.wrongRed;
      } else {
        backgroundColor = AppTheme.secondaryNavy.withValues(alpha: 0.6);
        borderColor = AppTheme.silverAccent.withValues(alpha: 0.4);
        textColor = AppTheme.textWhite;
        glowColor = AppTheme.silverAccent;
        shadowColor = Colors.black;
      }
    } else if (isAnswerSelected && isSelected) {
      // Yellow selection state (user just selected)
      backgroundColor = const Color(0xFFFFD700).withValues(alpha: 0.6);
      borderColor = const Color(0xFFFFD700);
      textColor = AppTheme.textWhite;
      glowColor = const Color(0xFFFFD700);
      shadowColor = const Color(0xFFFFD700);
    } else if (isCorrect) {
      backgroundColor = AppTheme.correctGreen.withValues(alpha: 0.4);
      borderColor = AppTheme.correctGreen;
      textColor = AppTheme.textWhite;
      glowColor = AppTheme.correctGreen;
      shadowColor = AppTheme.correctGreen;
    } else if (isWrong) {
      backgroundColor = AppTheme.wrongRed.withValues(alpha: 0.4);
      borderColor = AppTheme.wrongRed;
      textColor = AppTheme.textWhite;
      glowColor = AppTheme.wrongRed;
      shadowColor = AppTheme.wrongRed;
    } else if (isSelected) {
      backgroundColor = AppTheme.goldAccent.withValues(alpha: 0.4);
      borderColor = AppTheme.goldAccent;
      textColor = AppTheme.goldLight;
      glowColor = AppTheme.goldAccent;
      shadowColor = AppTheme.goldAccent;
    } else {
      backgroundColor = AppTheme.secondaryNavy.withValues(alpha: 0.6);
      borderColor = AppTheme.silverAccent.withValues(alpha: 0.4);
      textColor = AppTheme.textWhite;
      glowColor = AppTheme.silverAccent;
      shadowColor = Colors.black;
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              backgroundColor.withValues(alpha: 0.95),
              backgroundColor.withValues(alpha: 0.85),
              backgroundColor.withValues(alpha: 0.75),
            ],
            stops: const [0.0, 0.5, 1.0],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 2.5),
          boxShadow: [
            // 3D depth effect - top highlight
            BoxShadow(
              color: glowColor.withValues(alpha: 0.4),
              blurRadius: 20,
              spreadRadius: 1,
              offset: const Offset(-3, -3),
            ),
            // 3D depth effect - bottom shadow
            BoxShadow(
              color: shadowColor.withValues(alpha: 0.5),
              blurRadius: 15,
              spreadRadius: 3,
              offset: const Offset(4, 6),
            ),
            // Glow effect
            BoxShadow(
              color: glowColor.withValues(alpha: 0.2),
              blurRadius: 30,
              spreadRadius: 4,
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
                height: 3,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      glowColor.withValues(alpha: 0.0),
                      glowColor.withValues(alpha: 0.5),
                      glowColor.withValues(alpha: 0.0),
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
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        borderColor.withValues(alpha: 0.9),
                        borderColor.withValues(alpha: 0.7),
                      ],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: glowColor.withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 1,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      String.fromCharCode(65 + index), // A, B, C, D
                      style: TextStyle(
                        color: isCorrect || isWrong || isSelected
                            ? AppTheme.textWhite
                            : AppTheme.primaryDark,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      answer,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 6,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ).animate().fadeIn(duration: 300.ms, delay: (index * 100).ms).slideX(),
    );
  }
}
