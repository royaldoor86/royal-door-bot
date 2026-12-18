import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/royal_watch_model.dart';

class RoyalWatchService extends ChangeNotifier {
  RoyalWatchService({
    required this.roomId,
    required this.userId,
    required this.userName,
    FirebaseFirestore? firestore,
  }) : _db = firestore ?? FirebaseFirestore.instance {
    _docRef = _db
        .collection('rooms')
        .doc(roomId)
        .collection('royal_watch')
        .doc('state');
    _stateSub = _docRef.snapshots().listen(
      _onSnapshot,
      onError: (Object error) {
        debugPrint('RoyalWatch snapshot error: $error');
        _error = 'تعذر مزامنة حالة المشاهدة';
        notifyListeners();
      },
    );
    _startTimers();
  }

  final String roomId;
  final String userId;
  final String userName;
  final FirebaseFirestore _db;
  late final DocumentReference<Map<String, dynamic>> _docRef;

  static const _uuid = Uuid();

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _stateSub;
  StreamSubscription<YoutubePlayerValue>? _playerValueSub;
  StreamSubscription<YoutubeVideoState>? _videoStateSub;

  RoyalWatchState? state;
  YoutubePlayerController? playerController;

  String? _error;
  bool _disposed = false;
  bool _isSyncing = false;
  RoyalWatchState? _pendingSyncState;
  String? _lastAppliedCommandId;
  String? _lastLoadedVideoId;
  String? _loadedVideoId;
  bool _needsInitialLoad = false;
  bool _remoteApplying = false;
  bool _isSendingCommand = false;

  int _localPositionMs = 0;
  int _localDurationMs = 0;

  String _ownerId = '';
  List<String> _admins = const [];
  List<String> _moderators = const [];
  Map<String, dynamic> _moderatorPermissions = const {};

  Timer? _driftTimer;
  Timer? _positionReportTimer;

  String? get error => _error;
  bool get hasActiveWatch => state?.hasVideo == true;
  bool get isPlaying => state?.isPlaying == true;

  bool get canManageWatch {
    if (userId.isEmpty) return false;
    if (userId == _ownerId || _admins.contains(userId)) return true;
    if (!_moderators.contains(userId)) return false;
    return _moderatorPermissions['canControlWatch'] == true ||
        _moderatorPermissions['canManageActivities'] == true;
  }

  bool get canControlWatch =>
      canManageWatch || (state?.grantedControllerIds.contains(userId) ?? false);

  void updatePermissions({
    required String ownerId,
    required List<String> admins,
    required List<String> moderators,
    required Map<String, dynamic> moderatorPermissions,
  }) {
    _ownerId = ownerId;
    _admins = List<String>.from(admins);
    _moderators = List<String>.from(moderators);
    _moderatorPermissions = Map<String, dynamic>.from(moderatorPermissions);
    notifyListeners();
  }

  Future<RoyalWatchVideoInfo> fetchVideoInfo(String rawUrl) async {
    final videoId = YoutubePlayerController.convertUrlToId(rawUrl.trim());
    if (videoId == null || videoId.isEmpty) {
      throw const FormatException('رابط YouTube غير صالح');
    }

    String title = 'فيديو YouTube';
    String channel = '';
    try {
      final uri = Uri.https('www.youtube.com', '/oembed', {
        'url': 'https://www.youtube.com/watch?v=$videoId',
        'format': 'json',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map) {
          title = data['title']?.toString() ?? title;
          channel = data['author_name']?.toString() ?? '';
        }
      }
    } catch (e) {
      debugPrint('RoyalWatch oEmbed failed: $e');
    }

    return RoyalWatchVideoInfo(
      videoId: videoId,
      videoUrl: 'https://www.youtube.com/watch?v=$videoId',
      title: title,
      thumbnailUrl: 'https://img.youtube.com/vi/$videoId/hqdefault.jpg',
      channelTitle: channel,
    );
  }

  Future<void> startWatch(String rawUrl) async {
    if (!canManageWatch) {
      throw StateError('ليس لديك صلاحية التحكم في Royal Watch');
    }
    if (_isSendingCommand) return;

    _isSendingCommand = true;
    _error = null;
    try {
      final info = await fetchVideoInfo(rawUrl);
      final commandId = _uuid.v4();
      final now = DateTime.now();
      final payload = <String, dynamic>{
        'active': true,
        'videoId': info.videoId,
        'videoUrl': info.videoUrl,
        'title': info.title,
        'thumbnailUrl': info.thumbnailUrl,
        'channelTitle': info.channelTitle,
        'addedBy': userId,
        'addedByName': userName,
        'isPlaying': true,
        'positionMs': 0,
        'durationMs': 0,
        'lastCommand': 'load',
        'lastCommandId': commandId,
        'lastCommandBy': userId,
        'updatedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      };

      final previous = state;
      await _docRef.set(payload, SetOptions(merge: true));
      _lastAppliedCommandId = commandId;

      final controller = await _ensurePlayer(info.videoId);
      await controller.loadVideoById(videoId: info.videoId, startSeconds: 0);
      await controller.playVideo();
      _lastLoadedVideoId = info.videoId;
      _needsInitialLoad = false;

      state = RoyalWatchState.fromMap({
        ...?previous?.toMapForLocal(),
        ...payload,
        'updatedAt': now,
        'grantedControllerIds': previous?.grantedControllerIds ?? const [],
      });
      notifyListeners();
    } catch (e) {
      _error = e is FormatException ? e.message : 'تعذر بدء Royal Watch';
      notifyListeners();
      rethrow;
    } finally {
      _isSendingCommand = false;
    }
  }

  Future<void> togglePlayPause() async {
    if (!canControlWatch || state?.hasVideo != true) return;
    final shouldPlay = !state!.isPlaying;
    final positionMs = await _currentPositionMs();
    await _sendPlaybackCommand(
      command: shouldPlay ? 'play' : 'pause',
      isPlaying: shouldPlay,
      positionMs: positionMs,
    );

    final controller = playerController;
    if (controller != null) {
      try {
        if (shouldPlay) {
          await controller.playVideo();
        } else {
          await controller.pauseVideo();
        }
      } catch (_) {}
    }
  }

  Future<void> seekBy(int deltaSeconds) async {
    if (!canControlWatch || state?.hasVideo != true) return;
    final current = await _currentPositionMs();
    final max = state!.durationMs > 0 ? state!.durationMs : 1 << 31;
    final target = (current + deltaSeconds * 1000).clamp(0, max);
    await seekTo(target);
  }

  Future<void> seekTo(int positionMs) async {
    if (!canControlWatch || state?.hasVideo != true) return;
    final target = positionMs.clamp(
        0, state!.durationMs > 0 ? state!.durationMs : positionMs);
    await _sendPlaybackCommand(
      command: 'seek',
      isPlaying: state!.isPlaying,
      positionMs: target,
    );

    final controller = playerController;
    if (controller != null) {
      try {
        await controller.seekTo(
          seconds: target / 1000,
          allowSeekAhead: true,
        );
      } catch (_) {}
    }
  }

  Future<void> stopVideo() async {
    if (!canControlWatch || state?.hasVideo != true) return;
    final positionMs = await _currentPositionMs();
    await _sendPlaybackCommand(
      command: 'pause',
      isPlaying: false,
      positionMs: positionMs,
    );
    try {
      await playerController?.pauseVideo();
    } catch (_) {}
  }

  Future<void> endWatch() async {
    if (!canManageWatch || state?.hasVideo != true) return;
    final commandId = _uuid.v4();
    await _docRef.set({
      'active': false,
      'isPlaying': false,
      'lastCommand': 'end',
      'lastCommandId': commandId,
      'lastCommandBy': userId,
      'grantedControllerIds': <String>[],
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    _lastAppliedCommandId = commandId;
    await _disposePlayer();
    notifyListeners();
  }

  Future<void> grantControl(String targetUid) async {
    if (!canManageWatch || targetUid.isEmpty || targetUid == userId) return;
    await _docRef.set({
      'grantedControllerIds': FieldValue.arrayUnion([targetUid]),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastCommandBy': userId,
    }, SetOptions(merge: true));
  }

  Future<void> revokeControl(String targetUid) async {
    if (!canManageWatch || targetUid.isEmpty) return;
    await _docRef.set({
      'grantedControllerIds': FieldValue.arrayRemove([targetUid]),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastCommandBy': userId,
    }, SetOptions(merge: true));
  }

  Future<int> _currentPositionMs() async {
    if (_localPositionMs > 0) return _localPositionMs;
    final controller = playerController;
    if (controller != null) {
      try {
        final seconds = await controller.currentTime;
        if (seconds > 0) return (seconds * 1000).round();
      } catch (_) {}
    }
    return state?.expectedPositionMs() ?? 0;
  }

  Future<void> _sendPlaybackCommand({
    required String command,
    required bool isPlaying,
    required int positionMs,
  }) async {
    if (_isSendingCommand) return;
    _isSendingCommand = true;
    _error = null;
    try {
      final commandId = _uuid.v4();
      final durationMs =
          _localDurationMs > 0 ? _localDurationMs : (state?.durationMs ?? 0);
      await _docRef.set({
        'isPlaying': isPlaying,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'lastCommand': command,
        'lastCommandId': commandId,
        'lastCommandBy': userId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      _lastAppliedCommandId = commandId;
      state = state == null
          ? null
          : RoyalWatchState(
              active: state!.active,
              videoId: state!.videoId,
              videoUrl: state!.videoUrl,
              title: state!.title,
              thumbnailUrl: state!.thumbnailUrl,
              channelTitle: state!.channelTitle,
              addedBy: state!.addedBy,
              addedByName: state!.addedByName,
              isPlaying: isPlaying,
              positionMs: positionMs,
              durationMs: durationMs,
              lastCommand: command,
              lastCommandId: commandId,
              lastCommandBy: userId,
              updatedAt: DateTime.now(),
              grantedControllerIds: state!.grantedControllerIds,
            );
      notifyListeners();
    } catch (e) {
      _error = 'فشل إرسال أمر المشاهدة';
      notifyListeners();
      rethrow;
    } finally {
      _isSendingCommand = false;
    }
  }

  void _startTimers() {
    _driftTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_correctDrift());
    });
    _positionReportTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(_reportPosition());
    });
  }

  void _onSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    if (_disposed) return;
    final next = snapshot.exists
        ? RoyalWatchState.fromMap(snapshot.data() ?? const {})
        : null;
    final previousVideoId = state?.videoId;
    state = next;
    _error = null;

    if (next == null || !next.hasVideo) {
      _pendingSyncState = null;
      unawaited(_disposePlayer());
      notifyListeners();
      return;
    }

    if (next.lastCommandId.isNotEmpty &&
        next.lastCommandId != _lastAppliedCommandId) {
      _pendingSyncState = next;
      unawaited(_syncLoop());
    } else {
      if (_lastLoadedVideoId != next.videoId) {
        _pendingSyncState = next;
        unawaited(_syncLoop());
      } else {
        notifyListeners();
      }
    }

    if (previousVideoId != null && previousVideoId != next.videoId) {
      notifyListeners();
    }
  }

  Future<void> _syncLoop() async {
    if (_isSyncing) return;
    _isSyncing = true;
    try {
      while (_pendingSyncState != null && !_disposed) {
        final next = _pendingSyncState!;
        _pendingSyncState = null;
        await _applyRemoteState(next);
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _applyRemoteState(RoyalWatchState next) async {
    if (_disposed || !next.hasVideo) return;

    final isNewCommand = next.lastCommandId.isNotEmpty &&
        next.lastCommandId != _lastAppliedCommandId;
    if (isNewCommand) {
      _lastAppliedCommandId = next.lastCommandId;
    }

    final controller = await _ensurePlayer(next.videoId);
    final shouldLoad = _needsInitialLoad ||
        _lastLoadedVideoId != next.videoId ||
        (isNewCommand && next.lastCommand == 'load');

    _remoteApplying = true;
    try {
      if (shouldLoad) {
        await controller.loadVideoById(
          videoId: next.videoId,
          startSeconds: next.positionMs / 1000,
        );
        _lastLoadedVideoId = next.videoId;
        _needsInitialLoad = false;
      } else if (isNewCommand && next.lastCommand == 'seek') {
        await controller.seekTo(
          seconds: next.positionMs / 1000,
          allowSeekAhead: true,
        );
      }

      if (isNewCommand || shouldLoad) {
        if (next.isPlaying) {
          await controller.playVideo();
        } else {
          await controller.pauseVideo();
        }
      }
    } catch (e) {
      debugPrint('RoyalWatch apply failed: $e');
      _error = 'تعذر مزامنة الفيديو، تحقق من الاتصال';
    } finally {
      _remoteApplying = false;
    }

    _localDurationMs = next.durationMs;
    if (!next.isPlaying) {
      _localPositionMs = next.positionMs;
    }
    notifyListeners();
  }

  Future<YoutubePlayerController> _ensurePlayer(String videoId) async {
    if (playerController != null && _loadedVideoId == videoId) {
      return playerController!;
    }
    await _disposePlayer();

    const params = YoutubePlayerParams(
      mute: false,
      enableCaption: false,
      enableKeyboard: false,
      showControls: false,
      showFullscreenButton: false,
      playsInline: true,
      privacyEnhancedMode: true,
      pointerEvents: PointerEvents.none,
      interfaceLanguage: 'ar',
      videoStateUpdateInterval: 500,
    );

    final controller = YoutubePlayerController(key: videoId, params: params);
    playerController = controller;
    _loadedVideoId = videoId;
    _needsInitialLoad = true;
    _subscribePlayerStreams(controller);
    notifyListeners();
    return controller;
  }

  void _subscribePlayerStreams(YoutubePlayerController controller) {
    _playerValueSub?.cancel();
    _videoStateSub?.cancel();
    _localPositionMs = 0;
    _localDurationMs = 0;

    _playerValueSub = controller.stream.listen((value) {
      if (_disposed) return;
      final durationMs = value.metaData.duration.inMilliseconds;
      if (durationMs > 0) _localDurationMs = durationMs;

      if (value.playerState == PlayerState.ended &&
          canControlWatch &&
          state?.isPlaying == true &&
          !_remoteApplying &&
          !_isSendingCommand) {
        unawaited(_sendPlaybackCommand(
          command: 'pause',
          isPlaying: false,
          positionMs:
              _localDurationMs > 0 ? _localDurationMs : _localPositionMs,
        ));
      }
      notifyListeners();
    });

    _videoStateSub = controller.videoStateStream.listen((videoState) {
      if (_disposed) return;
      _localPositionMs = videoState.position.inMilliseconds;
      notifyListeners();
    });
  }

  Future<void> _correctDrift() async {
    final currentState = state;
    final controller = playerController;
    if (_disposed ||
        currentState == null ||
        !currentState.hasVideo ||
        !currentState.isPlaying ||
        controller == null ||
        _remoteApplying ||
        _isSendingCommand) {
      return;
    }

    final expected = currentState.expectedPositionMs();
    final local = _localPositionMs > 0 ? _localPositionMs : expected;
    if ((local - expected).abs() <= 3500) return;

    try {
      await controller.seekTo(seconds: expected / 1000, allowSeekAhead: true);
      _localPositionMs = expected;
    } catch (_) {}
  }

  Future<void> _reportPosition() async {
    final currentState = state;
    final controller = playerController;
    if (_disposed ||
        currentState == null ||
        !currentState.hasVideo ||
        !canControlWatch ||
        controller == null) {
      return;
    }

    final durationMs =
        _localDurationMs > 0 ? _localDurationMs : currentState.durationMs;
    final positionMs = _localPositionMs > 0
        ? _localPositionMs
        : currentState.expectedPositionMs();

    try {
      await _docRef.set({
        'isPlaying': currentState.isPlaying,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _disposePlayer() async {
    _playerValueSub?.cancel();
    _videoStateSub?.cancel();
    _playerValueSub = null;
    _videoStateSub = null;
    final controller = playerController;
    playerController = null;
    _loadedVideoId = null;
    _lastLoadedVideoId = null;
    _needsInitialLoad = false;
    _localPositionMs = 0;
    _localDurationMs = 0;
    if (controller != null) {
      try {
        await controller.close();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stateSub?.cancel();
    _driftTimer?.cancel();
    _positionReportTimer?.cancel();
    unawaited(_disposePlayer());
    super.dispose();
  }
}

extension on RoyalWatchState {
  Map<String, dynamic> toMapForLocal() => {
        'active': active,
        'videoId': videoId,
        'videoUrl': videoUrl,
        'title': title,
        'thumbnailUrl': thumbnailUrl,
        'channelTitle': channelTitle,
        'addedBy': addedBy,
        'addedByName': addedByName,
        'isPlaying': isPlaying,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'lastCommand': lastCommand,
        'lastCommandId': lastCommandId,
        'lastCommandBy': lastCommandBy,
        'updatedAt': updatedAt,
        'grantedControllerIds': grantedControllerIds,
      };
}
