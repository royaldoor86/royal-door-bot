import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../../../services/user_settings_service.dart';

class RoyalXoSoundService {
  static final RoyalXoSoundService _instance = RoyalXoSoundService._internal();
  factory RoyalXoSoundService() => _instance;
  RoyalXoSoundService._internal();

  AudioPlayer? _backgroundPlayer;
  AudioPlayer? _effectPlayer;
  bool _isMuted = false;
  bool _isDisposed = false;
  static bool _wasBackgroundPlaying = false;
  bool _isBackgroundPlaying = false;

  bool get isMuted => _isMuted;

  AudioPlayer get _backgroundAudioPlayer {
    if (_isDisposed || _backgroundPlayer == null) {
      _backgroundPlayer = AudioPlayer();
      _isDisposed = false;
    }
    return _backgroundPlayer!;
  }

  AudioPlayer get _effectAudioPlayer {
    if (_isDisposed || _effectPlayer == null) {
      _effectPlayer = AudioPlayer();
      _isDisposed = false;
    }
    return _effectPlayer!;
  }

  void toggleMute() {
    _isMuted = !_isMuted;
    if (_isMuted) {
      _backgroundAudioPlayer.pause();
    } else {
      // Unmute - resume if background was playing
      if (_wasBackgroundPlaying) {
        _backgroundAudioPlayer.resume();
      }
    }
  }

  Future<void> _playEffect(String assetPath) async {
    if (_isMuted ||
        _isDisposed ||
        !UserSettingsService.soundEffectsEnabled) {
      return;
    }
    try {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.release);
      await player.play(AssetSource(assetPath));
      player.onPlayerComplete.listen((_) {
        player.dispose();
      });
    } catch (e) {
      debugPrint('Error playing effect sound: $e');
    }
  }

  Future<void> playClick() async {
    await _playEffect('sounds/click.mp3');
  }

  Future<void> playWin() async {
    await _playEffect('sounds/win1.mp3');
  }

  Future<void> playLose() async {
    await _playEffect('sounds/lose.mp3');
  }

  Future<void> playGems() async {
    await _playEffect('sounds/gems.mp3');
  }

  Future<void> playCoins() async {
    await _playEffect('sounds/coins.mp3');
  }

  Future<void> playX() async {
    await _playEffect('sounds/x.mp3');
  }

  Future<void> playO() async {
    await _playEffect('sounds/o.mp3');
  }

  Future<void> playBackground() async {
    if (_isMuted || _isDisposed) return;
    try {
      await _backgroundAudioPlayer.setReleaseMode(ReleaseMode.loop);
      await _backgroundAudioPlayer.play(AssetSource('sounds/background.mp3'));
      _wasBackgroundPlaying = true;
      _isBackgroundPlaying = true;
    } catch (e) {
      debugPrint('Error playing background sound: $e');
    }
  }

  Future<void> stopBackground() async {
    if (_isDisposed) return;
    try {
      await _backgroundAudioPlayer.stop();
      _wasBackgroundPlaying = false;
      _isBackgroundPlaying = false;
    } catch (e) {
      debugPrint('Error stopping background sound: $e');
    }
  }

  void dispose() {
    _isDisposed = true;
    _isBackgroundPlaying = false;
    _wasBackgroundPlaying = false;
    _backgroundPlayer?.stop();
    _backgroundPlayer?.dispose();
    _backgroundPlayer = null;
    _effectPlayer?.stop();
    _effectPlayer?.dispose();
    _effectPlayer = null;
  }

  void resetBackgroundState() {
    _wasBackgroundPlaying = false;
  }
}
