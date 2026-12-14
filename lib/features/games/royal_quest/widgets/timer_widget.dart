import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';

class TimerWidget extends StatelessWidget {
  final int remainingTime;
  final int totalTime;

  const TimerWidget({
    super.key,
    required this.remainingTime,
    required this.totalTime,
  });

  @override
  Widget build(BuildContext context) {
    final progress = remainingTime / totalTime;
    
    // Calculate color based on remaining time
    Color timerColor;
    if (progress > 0.6) {
      timerColor = const Color(0xFF4CAF50); // Green
    } else if (progress > 0.3) {
      timerColor = const Color(0xFFFFC107); // Yellow
    } else {
      timerColor = const Color(0xFFF44336); // Red
    }

    return Container(
      width: double.infinity,
      height: 24,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.primaryDark.withValues(alpha: 0.8),
            AppTheme.primaryDark.withValues(alpha: 0.6),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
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
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            // Background timer bar with gradient
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    timerColor.withValues(alpha: 0.3),
                    timerColor.withValues(alpha: 0.1),
                  ],
                ),
              ),
            ),
            // Progress bar
            FractionallySizedBox(
              widthFactor: progress.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      timerColor,
                      timerColor.withValues(alpha: 0.7),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: timerColor.withValues(alpha: 0.5),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
            // Timer text overlay
            Positioned.fill(
              child: Center(
                child: Text(
                  '$remainingTime ثانية',
                  style: TextStyle(
                    color: timerColor,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    shadows: const [
                      Shadow(
                        color: Colors.black,
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 300.ms);
  }
}
