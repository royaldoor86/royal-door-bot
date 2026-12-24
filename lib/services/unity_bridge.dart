import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'game_invite_service.dart';
import 'unity_game_service.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class UnityBridge {
  static const MethodChannel _channel = MethodChannel('com.royaldoor.unity');
  static UnityBridge? _instance;

  final Map<String, Function(Map<String, dynamic>)> _callbacks = {};
  final ValueNotifier<int?> pointsBalance = ValueNotifier<int?>(null);
  final _roomCreatedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _roomJoinedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _roomFailedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _gameFinishedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _closeUnityController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _backToGamesController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _friendPickerController =
      StreamController<Map<String, dynamic>>.broadcast();

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _pointsSubscription;
  bool _initialized = false;
  bool _unityReady = false;
  bool _unityClosing = false;
  Map<String, dynamic>? _pendingPlayerInfo;
  Map<String, dynamic>? _pendingGameData;
  Map<String, dynamic>? _pendingInviteData;
  Map<String, dynamic>? _pendingFriendInviteRequest;
  Map<String, dynamic>? _activeGameData;

  final Set<String> _processedMatchIds = {};

  @visibleForTesting
  Set<String> get processedMatchIdsForTesting => _processedMatchIds;

  UnityBridge._();

  static UnityBridge get instance => _instance ??= UnityBridge._();

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onUnityMessage' && call.arguments is String) {
        onUnityMessage(call.arguments as String);
      }
    });
    _authSubscription =
        FirebaseAuth.instance.authStateChanges().listen(_watchUserPoints);
    _watchUserPoints(FirebaseAuth.instance.currentUser);
  }

  void _watchUserPoints(User? user) {
    _pointsSubscription?.cancel();
    _pointsSubscription = null;
    if (user == null) {
      pointsBalance.value = null;
      if (_unityReady) unawaited(sendPlayerInfoToUnity());
      return;
    }
    _pointsSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
      final userData = snapshot.data() ?? <String, dynamic>{};
      final rawPoints = userData['points'];
      if (rawPoints is num && rawPoints.isFinite) {
        pointsBalance.value = rawPoints.toInt();
      }
      if (_unityReady) unawaited(sendPlayerInfoToUnity());
    }, onError: (Object error) {
      debugPrint('Unity balance listener failed: $error');
    });
  }

  Future<void> sendMessageToUnity({
    required String target,
    required String method,
    required String message,
  }) async {
    await initialize();
    await _sendUnityMessage(target, method, message);
  }

  void cachePlayerInfo({
    required String name,
    required String imageUrl,
    required int points,
    String? userId,
  }) {
    _pendingPlayerInfo = {
      'userId': userId ?? FirebaseAuth.instance.currentUser?.uid ?? '',
      'name': name,
      'imageUrl': imageUrl,
      'points': points,
    };
  }

  void cacheGameData(Map<String, dynamic> gameData) {
    _activeGameData = Map<String, dynamic>.from(gameData);
    _pendingGameData = Map<String, dynamic>.from(gameData);
    if (_unityReady) {
      _pendingGameData = null;
      unawaited(_deliverGameDataToUnity(gameData));
    }
  }

  void cacheInviteData(Map<String, dynamic> inviteData) {
    _pendingInviteData = Map<String, dynamic>.from(inviteData);
    if (_unityReady) {
      _pendingInviteData = null;
      unawaited(_sendUnityMessage(
        'PlayerInfoManager',
        'OnInviteReceived',
        jsonEncode(inviteData),
      ));
    }
  }

  Future<bool> reopenUnityWithFriendInvite(String friendId) async {
    final gameData = _activeGameData;
    if (friendId.isEmpty || gameData == null) return false;

    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return false;

    final payload = Map<String, dynamic>.from(gameData);
    _pendingGameData = payload;
    _pendingFriendInviteRequest = {'receiverId': friendId};

    try {
      await initialize();
      return await _channel.invokeMethod<bool>('openUnityGame', {
            'gameName': payload['gameName'] ?? 'Unity Game',
            'playerName': payload['name'] ?? 'Player',
            'playerPhotoUrl': payload['profilePic'] ?? '',
            'playerPoints': payload['points'] ?? 0,
            'gameId': payload['gameId'] ?? '',
            'entryCost': payload['entryCost'] ?? 0,
            'winReward': payload['winReward'] ?? 0,
            'userDataJson': jsonEncode(payload),
          }) ??
          false;
    } on PlatformException catch (error) {
      debugPrint('Could not reopen Unity for friend invite: ${error.message}');
      _pendingGameData = null;
      _pendingFriendInviteRequest = null;
      return false;
    }
  }

  // إرسال بيانات اللاعب إلى Unity بعد إنشاء Controller
  Future<void> sendPlayerInfoToUnity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      debugPrint('No user logged in, cannot send player info to Unity');
      return;
    }

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final userData = userDoc.data() ?? <String, dynamic>{};

      final pending = _pendingPlayerInfo;
      final name = pending?['name'] ??
          userData['name'] ??
          userData['displayName'] ??
          user.displayName ??
          'Player';
      final photoUrl = pending?['imageUrl'] ??
          userData['profilePic'] ??
          userData['avatarUrl'] ??
          userData['photoUrl'] ??
          user.photoURL ??
          '';
      final points = pending?['points'] is num
          ? (pending!['points'] as num).toInt()
          : userData['points'] is num
              ? (userData['points'] as num).toInt()
              : 0;

      final message = jsonEncode({
        'type': 'PLAYER_DATA',
        'action': 'setUserData',
        'userId': user.uid,
        'name': name,
        'imageUrl': photoUrl,
        'profilePic': photoUrl,
        'points': points,
      });

      await _sendUnityMessage(
          'MenuManager', 'SetPlayerInfoFromFlutter', message);
      await _sendUnityMessage(
          'PlayerInfoManager', 'SetPlayerInfoFromFlutter', message);
      await sendFriendsToUnity(userData);
      debugPrint(
          'Sent player info to Unity MenuManager & PlayerInfoManager: $message');
    } catch (e) {
      debugPrint('Failed to send player info to Unity: $e');
    }
  }

  Future<void> sendFriendsToUnity([
    Map<String, dynamic>? userData,
  ]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final profile = userData ??
          (await FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .get())
              .data() ??
          <String, dynamic>{};
      final friendIds = (profile['friends'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .where((id) => id.isNotEmpty && id != user.uid)
          .toSet()
          .toList();
      final friends = <Map<String, dynamic>>[];

      for (var start = 0; start < friendIds.length; start += 10) {
        final end = (start + 10).clamp(0, friendIds.length);
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .where(FieldPath.documentId, whereIn: friendIds.sublist(start, end))
            .get();
        friends.addAll(snapshot.docs.map((doc) {
          final data = doc.data();
          return {
            'userId': doc.id,
            'name': data['name'] ?? data['displayName'] ?? 'Player',
            'profilePic': data['profilePic'] ??
                data['avatarUrl'] ??
                data['photoUrl'] ??
                '',
          };
        }));
      }

      final message = jsonEncode({'friends': friends});
      await _sendUnityMessage('MenuManager', 'SetFriendsFromFlutter', message);
      await _sendUnityMessage(
          'PlayerInfoManager', 'SetFriendsFromFlutter', message);
    } catch (error) {
      debugPrint('Failed to send friends to Unity: $error');
    }
  }

  Future<bool> _sendUnityMessage(
      String target, String method, String message) async {
    try {
      return await _channel.invokeMethod<bool>('sendUnityMessage', {
            'target': target,
            'method': method,
            'message': message,
          }) ??
          false;
    } on PlatformException catch (error) {
      debugPrint('Could not send message to Unity: ${error.message}');
      return false;
    }
  }

  Future<void> _deliverGameDataToUnity(Map<String, dynamic> gameData) async {
    final message = jsonEncode(gameData);
    debugPrint('UnityBridge: Delivering user payload for ${gameData['gameId']}');

    final targets = <String>['StartMenu', 'PlayerInfoManager'];
    for (final target in targets) {
      final sent = await _sendUnityMessage(
        target,
        'SetUserDataFromFlutter',
        message,
      );
      debugPrint('UnityBridge: SetUserDataFromFlutter -> $target: $sent');
    }
  }

  Future<void> _closeUnityActivity() async {
    if (_unityClosing) return;
    _unityClosing = true;
    try {
      await _channel.invokeMethod<bool>('closeUnityGame');
      // Trigger the onCloseUnity stream
      _closeUnityController.add({});
    } on PlatformException catch (error) {
      _unityClosing = false;
      debugPrint('Could not close Unity activity: ${error.message}');
    }
  }

  void onUnityMessage(String rawMessage) {
    try {
      final decoded = jsonDecode(rawMessage);
      if (decoded is! Map<String, dynamic>) {
        debugPrint('Ignoring Unity message: expected a JSON object');
        return;
      }

      final type = (decoded['type'] ?? decoded['action']) as String?;
      if (type is! String || type.isEmpty) {
        debugPrint('Ignoring Unity message without a type');
        return;
      }

      debugPrint('UnityBridge: Received message from Unity - type: $type');
      _callbacks[type]?.call(decoded);

      switch (type) {
        case 'UnityReady':
          _unityReady = true;
          _unityClosing = false;
          debugPrint('UnityBridge: UnityReady received; sending cached game data');
          unawaited(sendFriendsToUnity());
          final pendingGameData = _pendingGameData;
          if (pendingGameData != null) {
            _pendingGameData = null;
            unawaited(_deliverGameDataToUnity(pendingGameData));
          } else {
            unawaited(sendPlayerInfoToUnity());
          }
          final pendingInviteData = _pendingInviteData;
          if (pendingInviteData != null) {
            _pendingInviteData = null;
            unawaited(_sendUnityMessage(
              'PlayerInfoManager',
              'OnInviteReceived',
              jsonEncode(pendingInviteData),
            ));
          }
          final pendingFriendInvite = _pendingFriendInviteRequest;
          if (pendingFriendInvite != null) {
            _pendingFriendInviteRequest = null;
            unawaited(_sendUnityMessage(
              'GameManager',
              'RequestGameInviteFromUnity',
              jsonEncode(pendingFriendInvite),
            ));
          }
          break;
        case 'EntryPointsRequested':
          unawaited(_handleEntryPointsRequest(decoded));
          break;
        case 'EntryPointsRefundRequested':
          unawaited(_handleRefund(decoded));
          break;
        case 'PlayerWon':
          unawaited(_handleMatchResult(decoded, 'win'));
          break;
        case 'PlayerLost':
          unawaited(_handleMatchResult(decoded, 'loss'));
          break;
        case 'SendGameInvite':
          unawaited(_handleGameInviteRequest(decoded));
          break;
        case 'OpenUnityFriendsPicker':
          unawaited(_handleOpenFriendsPicker(decoded));
          break;
        case 'room_created':
          _roomCreatedController.add(decoded);
          break;
        case 'room_joined':
          _roomJoinedController.add(decoded);
          unawaited(_updateInviteStatus(decoded, 'joined'));
          break;
        case 'room_failed':
          _roomFailedController.add(decoded);
          unawaited(_updateInviteStatus(decoded, 'failed'));
          break;
        case 'deductPoints':
        case 'addPoints':
          debugPrint('Ignoring unverified generic Unity points event: $type');
          break;
        case 'BackToGamesRequested':
          _unityReady = false;
          _backToGamesController.add(decoded);
          debugPrint('Unity requested return; exported Unity activity closes itself');
          break;
        case 'close_unity':
          _unityReady = false;
          _backToGamesController.add(decoded);
          if (decoded['activityClosed'] != true) {
            unawaited(_closeUnityActivity());
          }
          break;
        case 'exitGame':
          _unityReady = false;
          _backToGamesController.add(decoded);
          debugPrint('Unity exit requested; return is handled by MainActivity onActivityResult');
          break;
      }
    } on FormatException catch (error) {
      debugPrint('Ignoring invalid Unity JSON: ${error.message}');
    } catch (error) {
      debugPrint('Could not process Unity message: $error');
    }
  }

  Future<void> _handleOpenFriendsPicker(Map<String, dynamic> message) async {
    _unityReady = false;
    await _closeUnityActivity();
    _friendPickerController.add(message);
  }

  Future<void> _handleGameInviteRequest(Map<String, dynamic> message) async {
    final receiverId = message['receiverId'];
    final roomId = message['roomId'];
    if (receiverId is! String || roomId is! String) return;

    try {
      final gameId =
          (_activeGameData?['gameId'] ?? message['gameId'])?.toString();
      if (gameId == null || !UnityGameRegistry.isUnityGame(gameId)) {
        throw Exception('اللعبة غير مسجلة كإحدى ألعاب Unity');
      }
      final config = UnityGameRegistry.getGame(gameId);
      final inviteId = await GameInviteService().createUnityGameInvite(
        receiverId: receiverId,
        roomId: roomId,
        gameId: gameId,
        gameName: config.gameName,
        entryPoints:
            _positiveInteger(message['entryPoints']) ?? config.entryCost,
        winReward: config.winReward,
      );
      await _sendUnityMessage(
        'GameManager',
        'OnInviteSentFromFlutter',
        jsonEncode(
            {'success': true, 'receiverId': receiverId, 'inviteId': inviteId}),
      );
    } catch (error) {
      debugPrint('Could not create Royal Snake invite: $error');
      await _sendUnityMessage(
        'GameManager',
        'OnInviteSentFromFlutter',
        jsonEncode({
          'success': false,
          'receiverId': receiverId,
          'error': error.toString()
        }),
      );
    }
  }

  Future<void> _updateInviteStatus(
      Map<String, dynamic> message, String status) async {
    final inviteId = message['inviteId'];
    if (inviteId is! String || inviteId.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('gameInvites')
          .doc(inviteId)
          .update({
        'status': status,
        if (status == 'joined') 'joinedAt': FieldValue.serverTimestamp(),
        if (status == 'failed') 'failedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      debugPrint('Could not update Royal Snake invite status: $error');
    }
  }

  Future<void> _handleEntryPointsRequest(Map<String, dynamic> message) async {
    final matchId = message['matchId'];
    final amount = _positiveInteger(message['amount']);
    final gameId =
        (_activeGameData?['gameId'] ?? message['gameId'])?.toString();
    if (matchId is! String || matchId.isEmpty || amount == null) {
      debugPrint('Rejecting invalid EntryPointsRequested payload');
      if (matchId is String && matchId.isNotEmpty) {
        await _sendUnityMessage(
            'GameManager',
            'ConfirmGameStartFromFlutter',
            jsonEncode({
              'approved': false,
              'balance': pointsBalance.value ?? 0,
              'matchId': matchId,
            }));
      }
      return;
    }
    if (gameId != 'royal_snake') {
      final expectedEntry = _positiveInteger(_activeGameData?['entryCost']);
      final approved = UnityGameRegistry.isUnityGame(gameId ?? '') &&
          expectedEntry == amount;
      final balance = pointsBalance.value ?? await _readServerBalance() ?? 0;
      await _sendUnityMessage(
        'GameManager',
        'ConfirmGameStartFromFlutter',
        jsonEncode({
          'approved': approved,
          'balance': balance,
          'matchId': matchId,
        }),
      );
      return;
    }

    var approved = false;
    var balance = pointsBalance.value ?? 0;
    try {
      final result = await _processMatch('start', matchId, amount: amount);
      approved = result['approved'] == true;
      balance = _positiveOrZeroInteger(result['balance']) ?? balance;
      pointsBalance.value = balance;
    } catch (error) {
      debugPrint('Unity match entry was rejected after server error: $error');
      balance = await _readServerBalance() ?? balance;
    }
    await _sendUnityMessage(
        'GameManager',
        'ConfirmGameStartFromFlutter',
        jsonEncode({
          'approved': approved,
          'balance': balance,
          'matchId': matchId,
        }));
    await _sendPointsToUnity(balance);
  }

  Future<void> _handleMatchResult(
      Map<String, dynamic> message, String action) async {
    final matchId = message['matchId'];
    if (matchId is! String || matchId.isEmpty) {
      debugPrint('Ignoring $action event without a matchId');
      return;
    }
    final idempotencyKey = '${action}_$matchId';
    if (_processedMatchIds.contains(idempotencyKey)) {
      debugPrint('Ignoring duplicate $action event for matchId: $matchId');
      return;
    }
    try {
      final gameId =
          (_activeGameData?['gameId'] ?? message['gameId'])?.toString();
      if (gameId != 'royal_snake') {
        if (!UnityGameRegistry.isUnityGame(gameId ?? '')) return;
        final registeredGameId = gameId!;
        if (action == 'win') {
          final reward =
              _positiveOrZeroInteger(_activeGameData?['winReward']) ??
                  UnityGameRegistry.getGame(registeredGameId).winReward;
          final success = await UnityGameService.instance.addWinReward(
            gameId: registeredGameId,
            winReward: reward,
            matchId: matchId,
          );
          if (!success) return;
        } else {
          final recordedBalance =
              await UnityGameService.instance.recordGameLoss(
            gameId: registeredGameId,
            matchId: matchId,
          );
          if (recordedBalance == null) return;
        }
        final balance = await _readServerBalance();
        if (balance != null) {
          pointsBalance.value = balance;
          _processedMatchIds.add(idempotencyKey);
          while (_processedMatchIds.length > 1000) {
            _processedMatchIds.remove(_processedMatchIds.first);
          }
          await _sendPointsToUnity(balance);
        }
        _gameFinishedController.add({...message, 'action': action});
        return;
      }

      Map<String, dynamic>? result;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          result = await _processMatch(action, matchId);
          break;
        } on FirebaseFunctionsException catch (error) {
          const retryableCodes = {
            'unavailable',
            'deadline-exceeded',
            'internal',
            'unknown',
          };
          if (!retryableCodes.contains(error.code) || attempt == 2) rethrow;
          await Future<void>.delayed(
              Duration(milliseconds: 300 * (attempt + 1)));
        }
      }
      if (result == null) return;
      final balance = _positiveOrZeroInteger(result['balance']);
      if (balance == null) return;
      pointsBalance.value = balance;
      _processedMatchIds.add(idempotencyKey);
      while (_processedMatchIds.length > 1000) {
        _processedMatchIds.remove(_processedMatchIds.first);
      }
      await _sendPointsToUnity(balance);
      _gameFinishedController.add({...message, 'action': action});
    } catch (error) {
      debugPrint('Could not record Unity match $action: $error');
    }
  }

  Future<void> _handleRefund(Map<String, dynamic> message) async {
    final matchId = message['matchId'];
    final amount = _positiveInteger(message['amount']);
    if (matchId is! String || matchId.isEmpty || amount == null) {
      debugPrint('Ignoring invalid EntryPointsRefundRequested payload');
      return;
    }
    final idempotencyKey = 'refund_$matchId';
    if (_processedMatchIds.contains(idempotencyKey)) {
      debugPrint('Ignoring duplicate refund event for matchId: $matchId');
      return;
    }
    _processedMatchIds.add(idempotencyKey);
    while (_processedMatchIds.length > 1000) {
      _processedMatchIds.remove(_processedMatchIds.first);
    }
    try {
      final gameId =
          (_activeGameData?['gameId'] ?? message['gameId'])?.toString();
      if (gameId != 'royal_snake') {
        if (!UnityGameRegistry.isUnityGame(gameId ?? '')) return;
        final entryCost = _positiveInteger(_activeGameData?['entryCost']);
        if (entryCost == null || entryCost != amount) return;
        final balance = await UnityGameService.instance.refundEntryPoints(
          gameId: gameId!,
          matchId: matchId,
          entryCost: entryCost,
        );
        if (balance != null) {
          pointsBalance.value = balance;
          await _sendPointsToUnity(balance);
        }
        return;
      }
      final result = await _processMatch('refund', matchId, amount: amount);
      final balance = _positiveOrZeroInteger(result['balance']);
      if (balance != null) {
        pointsBalance.value = balance;
        await _sendPointsToUnity(balance);
      }
    } catch (error) {
      _processedMatchIds.remove(idempotencyKey);
      debugPrint('Could not refund Unity match entry: $error');
    }
  }

  Future<void> _sendPointsToUnity(int balance) async {
    final message = balance.toString();
    await _sendUnityMessage(
        'PlayerInfoManager', 'SetPlayerPointsFromFlutter', message);
    await _sendUnityMessage(
        'MenuManager', 'SetPlayerPointsFromFlutter', message);
  }

  Future<Map<String, dynamic>> _processMatch(
    String action,
    String matchId, {
    int? amount,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable('processRoyalSnakeMatch');
    final response = await callable.call({
      'action': action,
      'matchId': matchId,
      if (amount != null) 'amount': amount,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<int?> _readServerBalance() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    try {
      final snapshot =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final balance = snapshot.data()?['points'];
      return balance is num ? balance.toInt() : null;
    } catch (_) {
      return null;
    }
  }

  int? _positiveInteger(dynamic value) =>
      value is num && value.isFinite && value > 0 && value == value.toInt()
          ? value.toInt()
          : null;

  int? _positiveOrZeroInteger(dynamic value) =>
      value is num && value.isFinite && value >= 0 && value == value.toInt()
          ? value.toInt()
          : null;

  void registerCallback(
      String action, Function(Map<String, dynamic>) callback) {
    _callbacks[action] = callback;
  }

  void unregisterCallback(String action) => _callbacks.remove(action);

  Stream<Map<String, dynamic>> get onRoomCreated =>
      _roomCreatedController.stream;
  Stream<Map<String, dynamic>> get onRoomJoined => _roomJoinedController.stream;
  Stream<Map<String, dynamic>> get onRoomFailed => _roomFailedController.stream;
  Stream<Map<String, dynamic>> get onGameFinished =>
      _gameFinishedController.stream;
  Stream<Map<String, dynamic>> get onCloseUnity => _closeUnityController.stream;
  Stream<Map<String, dynamic>> get onBackToGamesRequested =>
      _backToGamesController.stream;
  Stream<Map<String, dynamic>> get onFriendPickerRequested =>
      _friendPickerController.stream;

  Future<void> dispose() async {
    await _authSubscription?.cancel();
    await _pointsSubscription?.cancel();
    await _roomCreatedController.close();
    await _roomJoinedController.close();
    await _roomFailedController.close();
    await _gameFinishedController.close();
    await _closeUnityController.close();
    _callbacks.clear();
    _initialized = false;
  }
}
