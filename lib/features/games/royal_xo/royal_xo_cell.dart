import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../royal_quest/theme/app_theme.dart';

class RoyalXoCell extends StatelessWidget {
  final String value;
  final bool isWinningCell;
  final VoidCallback onTap;
  final bool isEnabled;

  const RoyalXoCell({
    super.key,
    required this.value,
    required this.isWinningCell,
    required this.onTap,
    required this.isEnabled,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isEnabled ? onTap : null,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: value.isEmpty
                ? [
                    AppTheme.secondaryNavy.withValues(alpha: 0.6),
                    AppTheme.secondaryNavy.withValues(alpha: 0.4),
                  ]
                : [
                    AppTheme.goldAccent.withValues(alpha: 0.3),
                    AppTheme.goldAccent.withValues(alpha: 0.1),
                  ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isWinningCell
                ? AppTheme.goldLight
                : AppTheme.goldAccent.withValues(alpha: 0.5),
            width: isWinningCell ? 3 : 2,
          ),
          boxShadow: value.isEmpty
              ? []
              : [
                  BoxShadow(
                    color: (value == 'X' ? Colors.blue : Colors.purple)
                        .withValues(alpha: 0.4),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                  BoxShadow(
                    color: AppTheme.goldAccent.withValues(alpha: 0.3),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
        ),
        child: Center(
          child: value.isEmpty
              ? const SizedBox()
              : FittedBox(
                  fit: BoxFit.contain,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 50,
                      fontWeight: FontWeight.bold,
                      color: value == 'X' ? Colors.blue : Colors.purple,
                      shadows: [
                        Shadow(
                          color: value == 'X' ? Colors.blue : Colors.purple,
                          blurRadius: 20,
                          offset: const Offset(0, 2),
                        ),
                        const Shadow(
                          color: AppTheme.goldAccent,
                          blurRadius: 15,
                          offset: Offset(0, -2),
                        ),
                      ],
                    ),
                  ).animate().scale(duration: 300.ms, curve: Curves.elasticOut),
                ),
        ),
      ),
    );
  }
}
