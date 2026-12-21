// lib/services/effects/sync/effects_playback_coordinator.dart
import '../effects_coordinator.dart';
import '../effects_manifest.dart';

class EffectsPlaybackCoordinator {
  EffectsPlaybackCoordinator._();
  static final EffectsPlaybackCoordinator instance = EffectsPlaybackCoordinator._();

  final EffectsCoordinator _core = EffectsCoordinator.instance;

  bool isDuplicate(String? eventId) => _core.isDuplicateEvent(eventId);
  void markPlayed(String? eventId) => _core.markEventPlayed(eventId);

  Future<PreparedEffect> prepare(EffectRequest request,
      {bool waitForDownload = true,
      Duration timeout = const Duration(seconds: 10),
      void Function(double progress)? onProgress,
      bool forPreload = false}) {
    return _core.prepare(request,
        waitForDownload: waitForDownload,
        timeout: timeout,
        onProgress: onProgress,
        forPreload: forPreload);
  }

  Future<void> waitForPlayAt(DateTime? playAt) =>
      _core.waitForPlayAt(playAt);
}
