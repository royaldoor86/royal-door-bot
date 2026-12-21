// lib/services/effects/effects_media_resolver.dart
import 'effects_manifest.dart';
import '../storage_service.dart';

class EffectsMediaResolver {
  EffectsMediaResolver._();
  static final EffectsMediaResolver instance = EffectsMediaResolver._();

  Future<EffectRequest> fromLegacy({
    String? effectId,
    int? effectVersion,
    String kind = 'gift',
    String imageUrl = '',
    String? videoUrl,
    String? soundUrl,
    String? thumbnailUrl,
    String? eventId,
    DateTime? playAt,
    Map<String, dynamic> raw = const {},
  }) async {
    return EffectRequest(
      effectId: effectId,
      effectVersion: effectVersion,
      kind: kind,
      fallbackImageUrl: imageUrl,
      fallbackVideoUrl: videoUrl ?? '',
      eventId: eventId,
      playAt: playAt,
      soundUrl: soundUrl,
      thumbnailUrl: thumbnailUrl,
      raw: raw,
    );
  }

  Future<String> resolveUrl(String url) => StorageService.resolveMediaUrl(url);
}
