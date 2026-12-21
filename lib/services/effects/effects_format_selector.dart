// lib/services/effects/effects_format_selector.dart
import 'effects_manifest.dart';
import 'effects_settings_service.dart';

class EffectsFormatSelector {
  EffectsFormatSelector._();

  static EffectFormatAsset? select(EffectManifestVersion version,
      {required bool wantVideo, bool preferLowData = false}) {
    final assets = version.formats.values.toList();
    if (assets.isEmpty) return null;

    final filtered = assets.where((a) {
      if (wantVideo) return a.isVideo;
      return !a.isVideo;
    }).toList();
    final pool = filtered.isNotEmpty ? filtered : assets;

    if (preferLowData || EffectsSettingsService.instance.settings.preferLowData) {
      return pool.reduce((a, b) => a.sizeBytes <= b.sizeBytes ? a : b);
    }

    // فضّل الترتيب المعلن ثم mp4 للفيديو ثم الأصغر للحجم المتقارب
    for (final key in version.fallbackOrder) {
      for (final a in pool) {
        if (a.formatKey == key) return a;
      }
    }
    if (wantVideo) {
      for (final a in pool) {
        if (a.mimeType == 'video/mp4' || a.formatKey.contains('mp4')) return a;
      }
    }
    return pool.reduce((a, b) => a.sizeBytes <= b.sizeBytes ? a : b);
  }
}
