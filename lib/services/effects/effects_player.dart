// lib/services/effects/effects_player.dart
import 'dart:io';

import 'package:video_player/video_player.dart';

import 'effects_coordinator.dart';
import 'effects_manifest.dart';

class EffectsPlayer {
  EffectsPlayer._();

  static Future<PreparedEffect> prepare(EffectRequest request,
      {bool waitForDownload = true,
      Duration timeout = const Duration(seconds: 10),
      void Function(double progress)? onProgress,
      bool forPreload = false}) {
    return EffectsCoordinator.instance.prepare(request,
        waitForDownload: waitForDownload,
        timeout: timeout,
        onProgress: onProgress,
        forPreload: forPreload);
  }

  static VideoPlayerController createVideoController(PreparedEffect effect,
      {String? remoteUrl}) {
    if (effect.hasLocal) {
      return VideoPlayerController.file(File(effect.localPath!));
    }
    final url = (remoteUrl != null && remoteUrl.isNotEmpty)
        ? remoteUrl
        : effect.remoteUrl;
    return VideoPlayerController.networkUrl(Uri.parse(url));
  }

  static bool isVideo(PreparedEffect effect) =>
      effect.isVideo || effect.playbackKind == 'video';

  static bool isImage(PreparedEffect effect) =>
      !effect.isVideo && effect.playbackKind != 'lottie';
}
