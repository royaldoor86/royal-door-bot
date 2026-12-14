import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../royal_quest/theme/app_theme.dart';
import 'royal_xo_cell.dart';

class RoyalXoBoard extends StatelessWidget {
  final List<String> board;
  final List<bool> winningCells;
  final Function(int, int) onCellTap;
  final bool isEnabled;

  const RoyalXoBoard({
    super.key,
    required this.board,
    required this.winningCells,
    required this.onCellTap,
    required this.isEnabled,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double spacing = constraints.maxWidth * 0.03;
        
        return Container(
          padding: EdgeInsets.all(constraints.maxWidth * 0.05),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.primaryNavy.withValues(alpha: 0.85),
                AppTheme.primaryDark.withValues(alpha: 0.95),
              ],
            ),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: AppTheme.goldAccent.withValues(alpha: 0.6),
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.goldAccent.withValues(alpha: 0.3),
                blurRadius: 30,
                spreadRadius: 2,
              ),
            ],
          ),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: spacing,
              mainAxisSpacing: spacing,
            ),
            itemCount: 9,
            itemBuilder: (context, index) {
              int row = index ~/ 3;
              int col = index % 3;
              
              return RoyalXoCell(
                value: board[index],
                isWinningCell: winningCells[index],
                onTap: () => onCellTap(row, col),
                isEnabled: isEnabled && board[index].isEmpty,
              ).animate().fadeIn(
                duration: 300.ms,
                delay: (index * 50).ms,
              ).scale();
            },
          ),
        );
      }
    );
  }
}

