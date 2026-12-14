import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../services/wallet_service.dart';
import '../../../models/wallet_model.dart';
import 'royal_xo_ai.dart';
import 'royal_xo_online.dart';
import 'royal_xo_sound_service.dart';

enum GameMode { singlePlayer, multiplayer, online }
enum GameStatus { playing, won, draw, idle, waiting }

class RoyalXoProvider with ChangeNotifier {
  // لوحة اللعبة 3x3 مسطحة (9 خانات)
  List<String> _board = List.filled(9, '');
  
  // حالة اللعبة
  GameStatus _status = GameStatus.idle;
  GameMode _mode = GameMode.singlePlayer;
  
  // اللاعب الحالي
  String _currentPlayer = 'X';
  
  // الفائز
  String? _winner;
  
  // النتائج
  int _playerXScore = 0;
  int _playerOScore = 0;
  
  // أسماء اللاعبين وصورهم
  String _playerXName = 'أنت';
  String _playerOName = 'الخصم';
  String? _playerXPhoto;
  String? _playerOPhoto;
  
  // هل الكمبيوتر يلعب حالياً
  bool _isAIPlaying = false;
  
  // معلومات الأونلاين
  final RoyalXoOnline _onlineService = RoyalXoOnline();
  String? _roomId;
  String? _myPlayerSymbol;
  bool _isHost = false;
  StreamSubscription? _roomSubscription;

  // إعدادات نقاط الدخول وهدية الفوز
  String _currency = 'points';
  int _entryCost = 10;
  int _rewardAmount = 15;
  bool _hasPaid = false;
  
  // خدمة الصوت والمحفظة
  final RoyalXoSoundService _soundService = RoyalXoSoundService();
  final WalletService _walletService = WalletService();
  bool _isDisposed = false;

  RoyalXoProvider({
    GameMode mode = GameMode.singlePlayer,
    String currency = 'points',
    int entryCost = 10,
    int rewardAmount = 15,
    bool autoStartMatchmaking = false,
    String? joinRoomId,
  }) {
    _mode = mode;
    _currency = currency;
    _entryCost = entryCost;
    _rewardAmount = rewardAmount;
    
    // جلب بيانات اللاعب الحالي
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _playerXName = user.displayName ?? 'أنت';
      _playerXPhoto = user.photoURL;
    }

    // إذا كان ضد الجهاز، نضع صورة روبوت
    if (_mode == GameMode.singlePlayer) {
      _playerOName = 'الجهاز الملكي (AI)';
      _playerOPhoto = 'https://firebasestorage.googleapis.com/v0/b/royaldoor86-e6489.appspot.com/o/assets%2Frobot_avatar.png?alt=media'; // Example URL
    }
    
    resetGame();
    
    if (autoStartMatchmaking) {
      startMatchmaking();
    } else if (joinRoomId != null) {
      _roomId = joinRoomId;
      joinOnlineRoom(joinRoomId).then((success) {
        if (success) {
          _roomId = joinRoomId;
          listenToOnlineRoom();
        }
      });
    }
  }

  /// خصم نقاط الدخول الداخلية لبدء الجولة
  Future<bool> payEntryPoints() async {
    if (_entryCost <= 0) {
      _hasPaid = true;
      return true;
    }

    final wallet = await _walletService.getWallet(_currency);
    if (wallet == null || wallet.balance < _entryCost) {
      return false;
    }

    try {
      await _walletService.updateWalletAfterTrade(
        walletType: _currency,
        profitLoss: -_entryCost.toDouble(),
        isWin: false,
      );
      _hasPaid = true;
      return true;
    } catch (e) {
      debugPrint('RoyalXoProvider: Error paying entry fee: $e');
      return false;
    }
  }

  // Getters
  List<String> get board => _board;
  GameStatus get status => _status;
  GameMode get mode => _mode;
  String get currentPlayer => _currentPlayer;
  String? get winner => _winner;
  int get playerXScore => _playerXScore;
  int get playerOScore => _playerOScore;
  String get playerXName => _playerXName;
  String get playerOName => _playerOName;
  String? get playerXPhoto => _playerXPhoto;
  String? get playerOPhoto => _playerOPhoto;
  bool get isAIPlaying => _isAIPlaying;
  String? get roomId => _roomId;
  String? get myPlayerSymbol => _myPlayerSymbol;
  bool get isHost => _isHost;
  String get currency => _currency;
  int get entryCost => _entryCost;
  int get rewardAmount => _rewardAmount;
  bool get hasPaid => _hasPaid;

  /// بدء لعبة جديدة
  void startGame(GameMode mode, {String? playerXName, String? playerOName, String? playerXPhoto, String? playerOPhoto}) {
    _mode = mode;
    _playerXName = playerXName ?? 'أنت';
    _playerOName = playerOName ?? (mode == GameMode.singlePlayer ? 'AI' : 'اللاعب الثاني');
    _playerXPhoto = playerXPhoto;
    _playerOPhoto = playerOPhoto;
    
    // في وضع الأونلاين، لا نريد تصفير الحالة يدوياً لأنها تعتمد على السيرفر
    if (mode != GameMode.online) {
      resetGame();
    } else {
      // فقط تصفير اللوحة والبيانات المحلية
      _board = List.filled(9, '');
      _currentPlayer = 'X';
      _winner = null;
      notifyListeners();
    }
  }

  /// إعادة تعيين اللعبة
  void resetGame() {
    _board = List.filled(9, '');
    _status = _mode == GameMode.online ? GameStatus.waiting : GameStatus.playing;
    _currentPlayer = 'X';
    _winner = null;
    _isAIPlaying = false;
    notifyListeners();
  }

  /// تنفيذ حركة
  Future<void> makeMove(int row, int col) async {
    if (_status != GameStatus.playing) return;
    final int index = row * 3 + col;
    if (_board[index].isNotEmpty) return;
    if (_isAIPlaying) return;

    // في وضع الأونلاين، تحقق من أن دورك
    if (_mode == GameMode.online && _currentPlayer != _myPlayerSymbol) {
      return;
    }

    if (_mode == GameMode.online && _roomId != null) {
      // إرسال الحركة للسيرفر
      final success = await _onlineService.makeMove(_roomId!, row, col, _myPlayerSymbol!);
      if (!success) {
        debugPrint('Failed to make online move');
      }
      return;
    }

    _board[index] = _currentPlayer;
    
    // تشغيل صوت الحركة
    if (_currentPlayer == 'X') {
      _soundService.playX();
    } else {
      _soundService.playO();
    }
    
    if (_checkWin(_currentPlayer)) {
      _status = GameStatus.won;
      _winner = _currentPlayer;
      if (_currentPlayer == 'X') {
        _playerXScore++;
      } else {
        _playerOScore++;
      }
    } else if (_checkDraw()) {
      _status = GameStatus.draw;
    } else {
      _currentPlayer = _currentPlayer == 'X' ? 'O' : 'X';
      
      // إذا كان وضع لاعب واحد والآن دور AI
      if (_mode == GameMode.singlePlayer && _currentPlayer == 'O') {
        _isAIPlaying = true;
        notifyListeners();
        _makeAIMove();
      }
    }
    
    notifyListeners();
  }

  /// حركة الذكاء الاصطناعي
  Future<void> _makeAIMove() async {
    await Future.delayed(const Duration(milliseconds: 500));
    
    if (_status != GameStatus.playing) return;
    
    final bestMove = RoyalXoAI.getBestMove(_board);
    final row = bestMove['row']!;
    final col = bestMove['col']!;
    
    if (row != -1 && col != -1) {
      final int index = row * 3 + col;
      _board[index] = 'O';
      
      if (_checkWin('O')) {
        _status = GameStatus.won;
        _winner = 'O';
        _playerOScore++;
      } else if (_checkDraw()) {
        _status = GameStatus.draw;
      } else {
        _currentPlayer = 'X';
      }
    }
    
    _isAIPlaying = false;
    notifyListeners();
  }

  /// فحص الفوز
  bool _checkWin(String player) {
    const winningCombinations = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8], // Rows
      [0, 3, 6], [1, 4, 7], [2, 5, 8], // Cols
      [0, 4, 8], [2, 4, 6]             // Diagonals
    ];

    for (var combo in winningCombinations) {
      if (_board[combo[0]] == player &&
          _board[combo[1]] == player &&
          _board[combo[2]] == player) {
        return true;
      }
    }
    return false;
  }

  /// فحص التعادل
  bool _checkDraw() {
    return _board.every((cell) => cell.isNotEmpty);
  }

  /// إعادة تعيين النتائج
  void resetScores() {
    _playerXScore = 0;
    _playerOScore = 0;
    notifyListeners();
  }

  /// إنشاء غرفة أونلاين
  Future<bool> createOnlineRoom({int? cost, String? currency}) async {
    debugPrint('RoyalXoProvider: Starting createOnlineRoom');
    
    // تسجيل نقاط الدخول للمضيف عند إنشاء الجولة
    final paid = await payEntryPoints();
    if (!paid) return false;

    final roomId = await _onlineService.createRoom(
      entryCost: cost ?? _entryCost,
      currency: currency ?? _currency,
    );
    
    if (roomId != null) {
      _roomId = roomId;
      _isHost = true;
      _myPlayerSymbol = 'X';
      _mode = GameMode.online;
      _status = GameStatus.waiting;
      
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _playerXName = user.displayName ?? 'المضيف (أنت)';
        _playerXPhoto = user.photoURL;
      }
      
      _playerOName = 'بانتظار لاعب...';
      _playerOPhoto = null;
      
      listenToOnlineRoom();
      notifyListeners();
      return true;
    }
    return false;
  }

  /// البحث عن مباراة (Matchmaking)
  Future<bool> startMatchmaking() async {
    _status = GameStatus.waiting;
    notifyListeners();

    // محاولة العثور على غرفة موجودة أولاً
    final foundRoomId = await _onlineService.findMatch(
      entryCost: _entryCost,
      currency: _currency,
    );

    if (foundRoomId != null) {
      final success = await joinOnlineRoom(foundRoomId);
      if (success) {
        return true;
      }
    }

    // إذا لم نجد، ننشئ غرفة جديدة
    return await createOnlineRoom();
  }

  /// الانضمام لغرفة أونلاين
  Future<bool> joinOnlineRoom(String roomId) async {
    final success = await _onlineService.joinRoom(roomId);
    if (success) {
      // خصم نقاط الدخول عند الانضمام بنجاح
      final paid = await payEntryPoints();
      if (!paid) {
        await _onlineService.leaveRoom(roomId);
        return false;
      }

      _roomId = roomId;
      _isHost = false;
      _myPlayerSymbol = 'O';
      _mode = GameMode.online;
      
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _playerOName = user.displayName ?? 'الضيف (أنت)';
        _playerOPhoto = user.photoURL;
      }

      listenToOnlineRoom();
      notifyListeners();
      return true;
    }
    return false;
  }

  /// إضافة الأرباح للمحفظة
  Future<void> addWinningsToWallet() async {
    if (!_hasPaid || _winner == null) return;
    
    // فحص إذا كنت أنت الفائز
    bool isMe = (_winner == _myPlayerSymbol) || (_mode != GameMode.online && _winner == 'X');
    if (!isMe) return;

    try {
      await _walletService.updateWalletAfterTrade(
        walletType: _currency,
        profitLoss: _rewardAmount.toDouble(),
        isWin: true,
      );
      // تجنب الإضافة المتكررة
      _hasPaid = false;
    } catch (e) {
      debugPrint('RoyalXoProvider: Error adding winnings: $e');
    }
    notifyListeners();
  }

  /// الاستماع لتغييرات الغرفة الأونلاين
  void listenToOnlineRoom() {
    debugPrint('RoyalXoProvider: Starting listenToOnlineRoom for $_roomId');
    
    _roomSubscription?.cancel();
    
    if (_roomId == null) return;

    _roomSubscription = _onlineService.listenToRoom(_roomId!).listen(
      (snapshot) {
        if (!snapshot.exists) {
          _status = GameStatus.idle;
          _roomId = null;
          notifyListeners();
          return;
        }

        final data = snapshot.data() as Map<String, dynamic>;
        
        // التحقق من انتهاء صلاحية الغرفة
        final expiresAt = data['expiresAt'] as String?;
        if (expiresAt != null && DateTime.parse(expiresAt).isBefore(DateTime.now())) {
          _status = GameStatus.idle;
          _roomId = null;
          notifyListeners();
          return;
        }
        
        try {
          _board = List<String>.from(data['board']);
        } catch (e) {
          debugPrint('RoyalXoProvider: Error parsing board: $e');
        }
        
        _currentPlayer = data['currentPlayer'] as String;
        _winner = data['winner'] as String?;
        
        if (data['status'] == 'waiting') {
          _status = GameStatus.waiting;
        } else if (data['status'] == 'playing') {
          _status = GameStatus.playing;
        } else if (data['status'] == 'finished') {
          if (_winner == 'draw') {
            _status = GameStatus.draw;
          } else {
            _status = GameStatus.won;
            // إضافة الأرباح تلقائياً للفائز
            addWinningsToWallet();
          }
        }

        if (data['guestName'] != null) {
          _playerOName = data['guestName'] as String;
        }
        if (data['guestPhoto'] != null) {
          _playerOPhoto = data['guestPhoto'] as String;
        }
        if (data['hostName'] != null) {
          _playerXName = data['hostName'] as String;
        }
        if (data['hostPhoto'] != null) {
          _playerXPhoto = data['hostPhoto'] as String;
        }

        notifyListeners();
      },
    );
  }

  /// مغادرة الغرفة الأونلاين
  Future<void> leaveOnlineRoom() async {
    if (_roomId != null) {
      await _onlineService.leaveRoom(_roomId!);
      _roomId = null;
      _myPlayerSymbol = null;
      _isHost = false;
      _status = GameStatus.idle;
      if (!_isDisposed) resetGame();
    }
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _roomSubscription?.cancel();
    super.dispose();
  }
}

