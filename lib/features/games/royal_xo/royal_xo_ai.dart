import 'dart:math';

/// خوارزمية Minimax لذكاء الاصطناعي في لعبة XO
class RoyalXoAI {
  /// حساب أفضل حركة للكمبيوتر باستخدام خوارزمية Minimax
  static Map<String, int> getBestMove(List<String> board) {
    int bestScore = -1000;
    int bestMoveRow = -1;
    int bestMoveCol = -1;

    for (int i = 0; i < 9; i++) {
      if (board[i].isEmpty) {
        board[i] = 'O';
        int score = _minimax(board, false);
        board[i] = '';

        if (score > bestScore) {
          bestScore = score;
          bestMoveRow = i ~/ 3;
          bestMoveCol = i % 3;
        }
      }
    }

    return {'row': bestMoveRow, 'col': bestMoveCol};
  }

  /// خوارزمية Minimax العودية
  static int _minimax(List<String> board, bool isMaximizing) {
    if (_checkWin(board, 'O')) {
      return 1;
    } else if (_checkWin(board, 'X')) {
      return -1;
    } else if (_checkDraw(board)) {
      return 0;
    }

    if (isMaximizing) {
      int bestScore = -1000;
      for (int i = 0; i < 9; i++) {
        if (board[i].isEmpty) {
          board[i] = 'O';
          int score = _minimax(board, false);
          board[i] = '';
          bestScore = max(score, bestScore);
        }
      }
      return bestScore;
    } else {
      int bestScore = 1000;
      for (int i = 0; i < 9; i++) {
        if (board[i].isEmpty) {
          board[i] = 'X';
          int score = _minimax(board, true);
          board[i] = '';
          bestScore = min(score, bestScore);
        }
      }
      return bestScore;
    }
  }

  /// فحص الفوز
  static bool _checkWin(List<String> board, String player) {
    const winningCombinations = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8],
      [0, 3, 6], [1, 4, 7], [2, 5, 8],
      [0, 4, 8], [2, 4, 6]
    ];

    for (var combo in winningCombinations) {
      if (board[combo[0]] == player &&
          board[combo[1]] == player &&
          board[combo[2]] == player) {
        return true;
      }
    }
    return false;
  }

  /// فحص التعادل
  static bool _checkDraw(List<String> board) {
    return board.every((cell) => cell.isNotEmpty);
  }
}

