// lib/services/effects/effects_coordinator.dart
import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';

import '../../services/storage_service.dart';
import 'effects_cache_service.dart';
import 'effects_downloader.dart';
import 'effects_manifest.dart';
import 'effects_manifest_service.dart';
import 'effects_settings_service.dart';

class EffectsCoordinator {
  EffectsCoordinator._();
  static final EffectsCoordinator instance = EffectsCoordinator._();

  final Set<String> _playedEvents = {};
  final List<String> _playedOrder = [];

  bool isDuplicateEvent(String? eventId) {
    if (eventId == null || eventId.isEmpty) return false;
    return _playedEvents.contains(eventId);
  }

  void markEventPlayed(String? eventId) {
    if (eventId == null || eventId.isEmpty) return;
    if (_playedEvents.contains(eventId)) return;
    _playedEvents.add(eventId);
    _playedOrder.add(eventId);
    if (_playedOrder.length > 300) {
      final old = _playedOrder.removeAt(0);
      _playedEvents.remove(old);
    }
  }

  Future<void> waitForPlayAt(DateTime? playAt, {Duration grace = const Duration(milliseconds: 900)}) async {
    if (playAt == null) return;
    final delay = playAt.add(grace).difference(DateTime.now());
    if (delay > Duration.zero) await Future.delayed(delay);
  }

  Future<PreparedEffect> prepare(
    EffectRequest request, {
    bool waitForDownload = true,
    Duration timeout = const Duration(seconds: 10),
    void Function(double progress)? onProgress,
    bool forPreload = false,
  }) async {
    if (!EffectsSettingsService.instance.settings.enabled || !request.hasManifest) {
      return _legacy(request);
    }

    try {
      final manifest = await EffectsManifestService.instance
          .getManifest(request.effectId!, version: request.effectVersion);
      if (manifest == null) return _legacy(request);

      final selection = EffectsManifestService.instance.selectAsset(manifest, request);
      if (selection == null) return _legacy(request);

      final asset = selection.asset;
      final remoteUrl = await _remoteUrl(asset);
      if (remoteUrl.isEmpty) return _legacy(request);

      final cache = EffectsCacheService.instance;
      final key = cache.cacheKey(request, asset);
      File? cached = await cache.getCachedFile(key, verifySha: false);
      if (cached != null) {
        cache.markInUse(key);
        _recordPlaybackStat(request.effectId, forPreload);
        return PreparedEffect(
          request: request,
          selection: selection,
          localPath: cached.path,
          remoteUrl: remoteUrl,
          playbackKind: _playbackKind(asset, selection.reason),
          usedLocal: true,
        );
      }

      if (!waitForDownload || !await EffectsDownloader.instance.canDownload(forPreload: forPreload)) {
        return PreparedEffect(
          request: request,
          selection: selection,
          remoteUrl: remoteUrl,
          playbackKind: _playbackKind(asset, selection.reason),
          usedLocal: false,
        );
      }

      final File downloaded;
      try {
        downloaded = await EffectsDownloader.instance
            .download(asset, cacheKey: key, onProgress: onProgress, forPreload: forPreload)
            .timeout(timeout);
      } catch (e) {
        _recordStat(request.effectId, 'failedCount');
        return PreparedEffect(
          request: request,
          selection: selection,
          remoteUrl: remoteUrl,
          playbackKind: _playbackKind(asset, selection.reason),
          usedLocal: false,
          error: e.toString(),
        );
      }

      // التحقق من السلامة قبل الاعتماد على الملف
      if (asset.sha256.isNotEmpty) {
        final actual = await cache.sha256File(downloaded);
        if (actual.toLowerCase() != asset.sha256.toLowerCase()) {
          try { await downloaded.delete(); } catch (_) {}
          return PreparedEffect(
            request: request,
            selection: selection,
            remoteUrl: remoteUrl,
            playbackKind: _playbackKind(asset, selection.reason),
            usedLocal: false,
            error: 'sha_mismatch',
          );
        }
      }

      final entry = await cache.commitDownload(
        key: key,
        effectId: request.effectId!,
        version: selection.version,
        formatKey: asset.formatKey,
        downloadedFile: downloaded,
        sizeBytes: asset.sizeBytes > 0 ? asset.sizeBytes : await downloaded.length(),
        sha256: asset.sha256,
      );
      cache.markInUse(entry.key);
      _recordStat(request.effectId, 'downloadCount');
      _recordPlaybackStat(request.effectId, forPreload);
      return PreparedEffect(
        request: request,
        selection: selection,
        localPath: entry.path,
        remoteUrl: remoteUrl,
        playbackKind: _playbackKind(asset, selection.reason),
        usedLocal: true,
        downloaded: true,
      );
    } catch (e) {
      return PreparedEffect(
        request: request,
        remoteUrl: _fallbackUrl(request),
        playbackKind: _legacyKind(request),
        usedLocal: false,
        error: e.toString(),
      );
    }
  }

  void _recordPlaybackStat(String? effectId, bool forPreload) {
    if (forPreload) return;
    _recordStat(effectId, 'playCount');
  }

  void _recordStat(String? effectId, String field) {
    if (effectId == null || effectId.isEmpty) return;
    FirebaseFunctions.instance
        .httpsCallable('recordEffectStat')
        .call({'effectId': effectId, 'field': field})
        .then((_) {}, onError: (Object _) {});
  }

  Future<String> _remoteUrl(EffectFormatAsset asset) async {
    if (asset.downloadUrl.isNotEmpty) return asset.downloadUrl;
    if (asset.storagePath.isNotEmpty) {
      try {
        return await StorageService.resolveMediaUrl(asset.storagePath);
      } catch (_) {}
    }
    return '';
  }

  String _fallbackUrl(EffectRequest r) {
    final v = r.fallbackVideoUrl.isNotEmpty ? r.fallbackVideoUrl : r.fallbackImageUrl;
    return v;
  }

  String _playbackKind(EffectFormatAsset asset, String reason) {
    if (asset.isLottie) return 'lottie';
    if (asset.isVideo) return 'video';
    if (asset.isAnimatedImage) return 'animatedImage';
    return 'image';
  }

  String _legacyKind(EffectRequest r) {
    final url = _fallbackUrl(r).toLowerCase();
    if (url.endsWith('.mp4') || url.endsWith('.mov') || url.endsWith('.webm')) return 'video';
    if (url.contains('.json')) return 'lottie';
    if (url.endsWith('.gif') || url.endsWith('.webp')) return 'animatedImage';
    return 'image';
  }

  PreparedEffect _legacy(EffectRequest r) {
    return PreparedEffect(
      request: r,
      remoteUrl: _fallbackUrl(r),
      playbackKind: _legacyKind(r),
      usedLocal: false,
    );
  }
}
