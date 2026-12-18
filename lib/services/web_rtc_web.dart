import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:flutter/foundation.dart';

@JS('window')
external JSObject get _window;

/// A service to handle WebRTC functionality using Agora Web SDK.
class WebRTCService {
  static final WebRTCService _instance = WebRTCService._internal();
  factory WebRTCService() => _instance;
  WebRTCService._internal();

  JSObject? _client;
  JSObject? _localAudioTrack;
  final List<JSObject> _remoteAudioTracks = <JSObject>[];

  final _volumeController = StreamController<double>.broadcast();
  Stream<double> get volumeStream => _volumeController.stream;

  final _connectionController = StreamController<bool>.broadcast();
  Stream<bool> get connectionStream => _connectionController.stream;

  bool _isInitialized = false;
  bool _isJoined = false;
  bool _beforeUnloadWired = false;
  bool _isMuted = false;
  bool _isSpeakerMuted = false;
  bool _isRemoteMuted = false;
  int? _localUid;
  int? get localUid => _localUid;

  final _speakerVolumesController =
      StreamController<List<Map<String, Object>>>.broadcast();
  Stream<List<Map<String, Object>>> get speakerVolumes =>
      _speakerVolumesController.stream;

  /// Retrieves the AGORA APP ID.
  String getAppId() {
    try {
      if (_window.hasProperty('AGORA_APP_ID'.toJS).toDart) {
        final appId = _window.getProperty('AGORA_APP_ID'.toJS);
        if (appId != null && appId is JSString) {
          return (appId).toDart;
        }
      }
      return '2042a5996de7444e9a72babc8527b25e';
    } catch (e) {
      return '2042a5996de7444e9a72babc8527b25e';
    }
  }

  bool _audioAutoplayBlocked = false;
  bool get audioAutoplayBlocked => _audioAutoplayBlocked;

  final _autoplayBlockedController = StreamController<bool>.broadcast();
  Stream<bool> get autoplayBlockedStream => _autoplayBlockedController.stream;

  Future<JSObject> _waitForAgoraRtc() async {
    for (var i = 0; i < 100; i++) {
      final agoraRtc = _window.getProperty('AgoraRTC'.toJS);
      if (agoraRtc != null) {
        return agoraRtc as JSObject;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw Exception("Agora Web SDK did not load within 10 seconds");
  }

  /// Initializes the Agora RTC Engine.
  Future<void> init() async {
    if (_isInitialized) return;

    try {
      debugPrint("🔄 Initializing Agora Web SDK");

      final agoraRtc = await _waitForAgoraRtc();

      if (!_beforeUnloadWired) {
        _window.callMethod('addEventListener'.toJS, 'beforeunload'.toJS,
            (() => leave().toJS).toJS);
        _beforeUnloadWired = true;
      }

      // Create a new client for the Agora SDK version 4.
      final clientOptions = JSObject();
      clientOptions.setProperty('mode'.toJS, 'live'.toJS);
      clientOptions.setProperty('codec'.toJS, 'vp8'.toJS);

      _client =
          agoraRtc.callMethod('createClient'.toJS, clientOptions) as JSObject;

      // Handle Autoplay policy.
      agoraRtc.setProperty(
          'onAudioAutoplayPaused'.toJS,
          (() {
            debugPrint(
                "🔇 Audio Autoplay blocked by browser. User interaction required.");
            _audioAutoplayBlocked = true;
            _autoplayBlockedController.add(true);
          }).toJS);

      _isInitialized = true;
      debugPrint("✅ Agora Web SDK initialized successfully");
    } catch (e) {
      debugPrint("❌ Agora Web SDK initialization error: $e");
      rethrow;
    }
  }

  /// Manually resumes audio context on user interaction.
  Future<void> resumeAudio() async {
    try {
      for (final track in _remoteAudioTracks) {
        final playPromise = track.callMethod('play'.toJS) as JSPromise;
        await playPromise.toDart;
      }
      _audioAutoplayBlocked = false;
      _autoplayBlockedController.add(false);
      debugPrint("🔊 Audio context resumed successfully");
    } catch (e) {
      debugPrint("❌ Error resuming audio: $e");
    }
  }

  /// Joins a channel with the specified ID.
  Future<void> joinChannel(
      {required String channelId,
      bool asSpeaker = false,
      String? token,
      int? uid}) async {
    if (!_isInitialized) {
      await init();
    }

    try {
      debugPrint(
          "🎤 Joining channel: $channelId as ${asSpeaker ? 'speaker' : 'audience'}");

      final appId = getAppId();
      _localUid = uid ?? (DateTime.now().millisecondsSinceEpoch % 4294967295);
      final joinUid = _localUid!;

      if (_client == null) throw Exception("Client not initialized");

      // Join channel — token مطلوب إذا كان التطبيق مفعّل أمان الشهادة
      final joinPromise = _client!.callMethod('join'.toJS, appId.toJS,
          channelId.toJS, token?.toJS, joinUid.toJS) as JSPromise;
      await joinPromise.toDart;

      // مؤشر حجم الصوت reveals من يتحدث (يطابق native volumeStream)
      try {
        final enableVolPromise =
            _client!.callMethod('enableAudioVolumeIndicator'.toJS) as JSPromise;
        await enableVolPromise.toDart;
        _client!.callMethod(
            'on'.toJS,
            'volume-indicator'.toJS,
            ((JSArray speakers) {
              final list = <Map<String, Object>>[];
              final length = speakers.length;
              for (var i = 0; i < length; i++) {
                final s = speakers[i] as JSObject;
                final uRaw = s.getProperty('uid'.toJS)?.dartify();
                final u = uRaw?.toString() ?? '';
                final level =
                    (s.getProperty('level'.toJS)?.dartify() as num?)?.toInt() ??
                        0;
                // uid 'local' أو uid المحلي → 0 لمطابقة سلوك Agora الأصلي
                final int speakerUid = (u == 'local' || u == joinUid.toString())
                    ? 0
                    : (int.tryParse(u) ?? joinUid);
                list.add({'uid': speakerUid, 'level': level});
              }
              _speakerVolumesController.add(list);
            }).toJS);
      } catch (e) {
        debugPrint("⚠️ volume indicator unavailable on web: $e");
      }

      if (asSpeaker) {
        final rolePromise =
            _client!.callMethod('setClientRole'.toJS, 'host'.toJS) as JSPromise;
        await rolePromise.toDart;
        await _publishLocalAudio();
      }

      // Subscribe to remote users.
      _client!.callMethod(
          'on'.toJS,
          'user-published'.toJS,
          ((JSObject user, JSString mediaType) {
            final type = mediaType.toDart;
            debugPrint("📥 Remote user published, mediaType: $type");

            final subscribePromise = _client!
                .callMethod('subscribe'.toJS, user, mediaType) as JSPromise;
            subscribePromise.toDart.then((_) {
              if (type == 'audio') {
                final remoteAudioTrack = user.getProperty('audioTrack'.toJS);
                if (remoteAudioTrack != null) {
                  final track = remoteAudioTrack as JSObject;
                  final playPromise =
                      track.callMethod('play'.toJS) as JSPromise;
                  playPromise.toDart.then((_) {
                    _remoteAudioTracks.add(track);
                    if (_isRemoteMuted) {
                      track.callMethod('setEnabled'.toJS, false.toJS);
                    }
                  });
                }
              }
            });
          }).toJS);

      _client!.callMethod(
          'on'.toJS,
          'user-unpublished'.toJS,
          ((JSObject user, JSString mediaType) {
            final type = mediaType.toDart;
            debugPrint("📤 Remote user unpublished, mediaType: $type");
            if (type == 'audio') {
              final remoteAudioTrack = user.getProperty('audioTrack'.toJS);
              if (remoteAudioTrack != null) {
                final track = remoteAudioTrack as JSObject;
                track.callMethod('stop'.toJS);
                _remoteAudioTracks.remove(track);
              }
            }
          }).toJS);

      _isJoined = true;
      _connectionController.add(true);
      debugPrint("✅ Joined channel successfully");
    } catch (e) {
      debugPrint("❌ Error joining channel: $e");
      rethrow;
    }
  }

  /// Leaves the current channel and releases every local and remote audio track.
  Future<void> leave() async {
    debugPrint("🚪 Leaving channel");

    await _unpublishLocalAudio();

    for (final track in _remoteAudioTracks) {
      try {
        track.callMethod('stop'.toJS);
        track.callMethod('close'.toJS);
      } catch (e) {
        debugPrint("⚠️ Failed to release remote audio track: $e");
      }
    }
    _remoteAudioTracks.clear();

    final client = _client;
    _client = null;
    if (client != null) {
      try {
        await _callPromiseMethod(client, 'leave');
      } catch (e) {
        debugPrint("⚠️ Failed to leave Agora channel: $e");
      }
    }

    _isJoined = false;
    _isInitialized = false;
    _localUid = null;
    _connectionController.add(false);
    debugPrint("✅ Left channel successfully");
  }

  Future<void> _callPromiseMethod(JSObject target, String method,
      [List<JSAny?> arguments = const []]) async {
    final result = target.callMethodVarArgs(method.toJS, arguments);
    if (result == null) {
      debugPrint("⚠️ Agora method '$method' returned null");
      return;
    }
    if (result is! JSPromise) {
      throw Exception("Agora method '$method' did not return a Promise");
    }
    await result.toDart;
  }

  Future<void> _unpublishLocalAudio() async {
    if (_client == null || _localAudioTrack == null) return;
    try {
      await _callPromiseMethod(_client!, 'unpublish', [_localAudioTrack!]);
    } finally {
      _localAudioTrack!.callMethod('stop'.toJS);
      _localAudioTrack!.callMethod('close'.toJS);
      _localAudioTrack = null;
    }
  }

  Future<void> _publishLocalAudio() async {
    final agoraRtc = await _waitForAgoraRtc();
    final trackPromise =
        agoraRtc.callMethod('createMicrophoneAudioTrack'.toJS) as JSPromise;
    _localAudioTrack = (await trackPromise.toDart) as JSObject;

    try {
      final playPromise =
          _localAudioTrack!.callMethod('play'.toJS) as JSPromise;
      await playPromise.toDart;

      await _callPromiseMethod(_client!, 'publish', [_localAudioTrack!]);
    } catch (e) {
      _localAudioTrack!.callMethod('stop'.toJS);
      _localAudioTrack!.callMethod('close'.toJS);
      _localAudioTrack = null;
      rethrow;
    }

    if (_isMuted) {
      _localAudioTrack!.callMethod('setEnabled'.toJS, false.toJS);
    }
  }

  Future<void> updateSpeakerRole(bool asSpeaker) async {
    if (_client == null || !_isJoined) return;

    await _callPromiseMethod(
        _client!, 'setClientRole', [asSpeaker ? 'host'.toJS : 'audience'.toJS]);

    if (asSpeaker && _localAudioTrack == null) {
      await _publishLocalAudio();
    } else if (!asSpeaker && _localAudioTrack != null) {
      await _unpublishLocalAudio();
    }
  }

  /// Mutes or unmutes the local audio track.
  Future<void> muteLocalAudio(bool muted) async {
    if (_localAudioTrack == null) return;

    try {
      _localAudioTrack!.callMethod('setEnabled'.toJS, (!muted).toJS);
      _isMuted = muted;
      debugPrint("🔇 Audio muted: $muted");
    } catch (e) {
      debugPrint("❌ Error muting audio: $e");
    }
  }

  /// Sets the speakerphone status.
  Future<void> setSpeakerphone(bool enabled) async {
    _isSpeakerMuted = !enabled;
    debugPrint("🔊 Speakerphone: $enabled");
  }

  /// Mutes or unmutes all subscribed remote audio tracks (room audio).
  Future<void> muteRemoteAudio(bool muted) async {
    _isRemoteMuted = muted;
    for (final track in _remoteAudioTracks) {
      try {
        track.callMethod('setEnabled'.toJS, (!muted).toJS);
      } catch (e) {
        debugPrint("⚠️ Failed to toggle remote audio track: $e");
      }
    }
    debugPrint("🔇 Remote audio ${muted ? "muted" : "unmuted"}");
  }

  /// Adjusts the recording signal volume. Not supported on web.
  Future<void> adjustRecordingSignalVolume(int volume) async {
    debugPrint("🎚️ Recording volume: $volume (not supported on web)");
  }

  /// Adjusts the playback signal volume. Not supported on web.
  Future<void> adjustPlaybackSignalVolume(int volume) async {
    debugPrint("🎚️ Playback volume: $volume (not supported on web)");
  }

  bool get isJoined => _isJoined;
  bool get isMuted => _isMuted;
  bool get isSpeakerMuted => _isSpeakerMuted;

  /// Disposes of the service and releases resources.
  void dispose() {
    leave();
    _volumeController.close();
    _speakerVolumesController.close();
    _connectionController.close();
    _autoplayBlockedController.close();
  }
}
