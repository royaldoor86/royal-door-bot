// lib/services/effects/effects_preload_service.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'effects_coordinator.dart';
import 'effects_manifest.dart';
import 'effects_settings_service.dart';

class EffectsPreloadService {
  EffectsPreloadService._();
  static final EffectsPreloadService instance = EffectsPreloadService._();

  bool _started = false;
  final Set<String> _queued = {};

  Future<void> init() async {
    if (_started) return;
    _started = true;
    await EffectsSettingsService.instance.load();
    unawaited(_run());
  }

  Future<void> preloadEffect(String effectId,
      {int? version, String kind = 'gift'}) async {
    if (effectId.isEmpty) return;
    final key = '$effectId|${version ?? 'latest'}';
    if (_queued.contains(key)) return;
    _queued.add(key);
    try {
      await EffectsCoordinator.instance.prepare(
        EffectRequest(effectId: effectId, effectVersion: version, kind: kind),
        waitForDownload: true,
        timeout: const Duration(seconds: 20),
        forPreload: true,
      );
      // إذا كان الملف محلياً فهو جاهز
    } catch (_) {}
    _queued.remove(key);
  }

  Future<void> _run() async {
    try {
      final settings = EffectsSettingsService.instance.settings;
      if (!settings.enabled) return;
      final results = await Connectivity().checkConnectivity();
      final wifi = results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
      final mobile = results.contains(ConnectivityResult.mobile);
      if ((!wifi && !mobile) ||
          (wifi && !settings.preloadOnWifi) ||
          (!wifi && mobile && !settings.preloadOnMobile)) {
        return;
      }
      final snap = await FirebaseFirestore.instance
          .collection('effects')
          .where('isActive', isEqualTo: true)
          .limit(40)
          .get();
      for (final doc in snap.docs) {
        final data = doc.data();
        final effectId = doc.id;
        final version = (data['currentVersion'] as num?)?.toInt();
        await preloadEffect(effectId, version: version, kind: 'generic');
      }
    } catch (_) {}
  }
}
