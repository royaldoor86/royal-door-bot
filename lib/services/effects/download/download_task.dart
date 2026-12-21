// lib/services/effects/download/download_task.dart
class EffectsDownloadTask {
  final String cacheKey;
  final String effectId;
  final int version;
  final String formatKey;
  final String url;
  final int sizeBytes;
  final String sha256;

  const EffectsDownloadTask({
    required this.cacheKey,
    required this.effectId,
    required this.version,
    required this.formatKey,
    required this.url,
    this.sizeBytes = 0,
    this.sha256 = '',
  });
}
