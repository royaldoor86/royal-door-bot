// lib/services/effects/effects_manifest.dart
// نماذج Manifest والوسائط للمؤثرات والهدايا.

class EffectFormatAsset {
  final String formatKey;
  final String storagePath;
  final String downloadUrl;
  final String mimeType;
  final String codec;
  final int width;
  final int height;
  final int durationMs;
  final int sizeBytes;
  final String sha256;
  final bool hasAlpha;
  final String quality;

  const EffectFormatAsset({
    required this.formatKey,
    this.storagePath = '',
    this.downloadUrl = '',
    this.mimeType = '',
    this.codec = '',
    this.width = 0,
    this.height = 0,
    this.durationMs = 0,
    this.sizeBytes = 0,
    this.sha256 = '',
    this.hasAlpha = false,
    this.quality = 'md',
  });

  bool get isVideo => mimeType.startsWith('video/') ||
      formatKey.contains('mp4') ||
      formatKey.contains('webm') ||
      formatKey.contains('mov');
  bool get isAnimatedImage => mimeType == 'image/gif' ||
      mimeType == 'image/webp' ||
      mimeType == 'image/apng' ||
      formatKey.contains('gif') ||
      formatKey.contains('webp') ||
      formatKey.contains('apng');
  bool get isImage => mimeType.startsWith('image/') || !isVideo;
  bool get isLottie => mimeType == 'application/json' ||
      storagePath.endsWith('.json') ||
      downloadUrl.contains('.json');

  factory EffectFormatAsset.fromMap(Map<String, dynamic> map) {
    return EffectFormatAsset(
      formatKey: (map['formatKey'] ?? map['key'] ?? '').toString(),
      storagePath: (map['storagePath'] ?? map['path'] ?? '').toString(),
      downloadUrl: (map['downloadUrl'] ?? map['url'] ?? '').toString(),
      mimeType: (map['mimeType'] ?? map['contentType'] ?? '').toString(),
      codec: (map['codec'] ?? '').toString(),
      width: _toInt(map['width']),
      height: _toInt(map['height']),
      durationMs: _toInt(map['durationMs'] ?? map['duration']),
      sizeBytes: _toInt(map['sizeBytes'] ?? map['size']),
      sha256: (map['sha256'] ?? map['checksum'] ?? '').toString(),
      hasAlpha: map['hasAlpha'] == true,
      quality: (map['quality'] ?? 'md').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'formatKey': formatKey,
        'storagePath': storagePath,
        'downloadUrl': downloadUrl,
        'mimeType': mimeType,
        'codec': codec,
        'width': width,
        'height': height,
        'durationMs': durationMs,
        'sizeBytes': sizeBytes,
        'sha256': sha256,
        'hasAlpha': hasAlpha,
        'quality': quality,
      };
}

class EffectManifestVersion {
  final int version;
  final int minAppVersion;
  final Map<String, EffectFormatAsset> formats;
  final List<String> fallbackOrder;
  final int createdAt;

  const EffectManifestVersion({
    required this.version,
    this.minAppVersion = 1,
    required this.formats,
    this.fallbackOrder = const [],
    this.createdAt = 0,
  });

  factory EffectManifestVersion.fromMap(int version, Map<String, dynamic> map) {
    final rawFormats = map['formats'];
    final formats = <String, EffectFormatAsset>{};
    if (rawFormats is Map) {
      rawFormats.forEach((key, value) {
        if (value is Map) {
          final asset = EffectFormatAsset.fromMap(
              Map<String, dynamic>.from(value.cast<dynamic, dynamic>()));
          final formatKey = asset.formatKey.isNotEmpty
              ? asset.formatKey
              : key.toString();
          formats[formatKey] = EffectFormatAsset(
            formatKey: formatKey,
            storagePath: asset.storagePath,
            downloadUrl: asset.downloadUrl,
            mimeType: asset.mimeType,
            codec: asset.codec,
            width: asset.width,
            height: asset.height,
            durationMs: asset.durationMs,
            sizeBytes: asset.sizeBytes,
            sha256: asset.sha256,
            hasAlpha: asset.hasAlpha,
            quality: asset.quality,
          );
        }
      });
    }
    final fallback = (map['fallbackOrder'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const <String>[];
    return EffectManifestVersion(
      version: version,
      minAppVersion: _toInt(map['minAppVersion'] ?? map['min_app_version']),
      formats: formats,
      fallbackOrder: fallback,
      createdAt: _toInt(map['createdAt'] ?? map['created_at']),
    );
  }
}

class EffectsManifest {
  final String effectId;
  final int currentVersion;
  final Map<int, EffectManifestVersion> versions;
  final int updatedAt;
  final String source;

  const EffectsManifest({
    required this.effectId,
    required this.currentVersion,
    required this.versions,
    this.updatedAt = 0,
    this.source = 'unknown',
  });

  EffectManifestVersion? version(int? requested) {
    final v = requested ?? currentVersion;
    return versions[v] ?? versions[currentVersion];
  }

  factory EffectsManifest.fromMap(String effectId, Map<String, dynamic> map,
      {String source = 'unknown'}) {
    final versions = <int, EffectManifestVersion>{};
    final rawVersions = map['versions'];
    if (rawVersions is Map) {
      rawVersions.forEach((key, value) {
        final v = int.tryParse(key.toString()) ?? (value is Map ? _toInt(value['version']) : 0);
        if (v > 0 && value is Map) {
          versions[v] = EffectManifestVersion.fromMap(
              v, Map<String, dynamic>.from(value.cast<dynamic, dynamic>()));
        }
      });
    }
    // شكل مبسط: {version:3, formats:{...}}
    if (versions.isEmpty && map['formats'] is Map) {
      final v = _toInt(map['version'] ?? map['currentVersion']);
      versions[v] = EffectManifestVersion.fromMap(
          v, Map<String, dynamic>.from(map.cast<dynamic, dynamic>()));
    }
    return EffectsManifest(
      effectId: effectId,
      currentVersion:
          _toInt(map['currentVersion'] ?? map['current_version'] ?? map['version']) ,
      versions: versions,
      updatedAt: _toInt(map['updatedAt'] ?? map['updated_at']),
      source: source,
    );
  }

  Map<String, dynamic> toMap() => {
        'effectId': effectId,
        'currentVersion': currentVersion,
        'updatedAt': updatedAt,
        'versions': versions.map(
            (k, v) => MapEntry(k.toString(), {'version': v.version, 'formats': v.formats.map((fk, a) => MapEntry(fk, a.toMap())), 'fallbackOrder': v.fallbackOrder, 'minAppVersion': v.minAppVersion})),
      };
}

class EffectRequest {
  final String? effectId;
  final int? effectVersion;
  final String kind; // gift | entry_effect | hand_effect | room_theme | frame | vehicle | generic
  final String fallbackImageUrl;
  final String fallbackVideoUrl;
  final String? eventId;
  final DateTime? playAt;
  final String? soundUrl;
  final String? thumbnailUrl;
  final Map<String, dynamic> raw;

  const EffectRequest({
    this.effectId,
    this.effectVersion,
    this.kind = 'generic',
    this.fallbackImageUrl = '',
    this.fallbackVideoUrl = '',
    this.eventId,
    this.playAt,
    this.soundUrl,
    this.thumbnailUrl,
    this.raw = const {},
  });

  bool get hasManifest => effectId != null && effectId!.isNotEmpty;
  String get cacheScope => '${effectId ?? 'legacy'}_${effectVersion ?? 'latest'}';
}

class EffectSelection {
  final EffectFormatAsset asset;
  final int version;
  final String reason;
  const EffectSelection(this.asset, this.version, this.reason);
}

class PreparedEffect {
  final EffectRequest request;
  final EffectSelection? selection;
  final String? localPath;
  final String remoteUrl;
  final String playbackKind; // video | image | animatedImage | lottie | audio | none
  final bool usedLocal;
  final bool downloaded;
  final String? error;

  const PreparedEffect({
    required this.request,
    this.selection,
    this.localPath,
    this.remoteUrl = '',
    this.playbackKind = 'none',
    this.usedLocal = false,
    this.downloaded = false,
    this.error,
  });

  bool get hasLocal => localPath != null && localPath!.isNotEmpty;
  bool get isVideo => playbackKind == 'video';
  bool get isLottie => playbackKind == 'lottie';
}

class EffectsCacheEntry {
  final String key;
  final String effectId;
  final int version;
  final String formatKey;
  final String path;
  final int sizeBytes;
  final String sha256;
  int lastAccessedAt;
  final int createdAt;
  bool inUse;
  bool pinned;

  EffectsCacheEntry({
    required this.key,
    required this.effectId,
    required this.version,
    required this.formatKey,
    required this.path,
    this.sizeBytes = 0,
    this.sha256 = '',
    required this.lastAccessedAt,
    required this.createdAt,
    this.inUse = false,
    this.pinned = false,
  });

  Map<String, dynamic> toMap() => {
        'key': key,
        'effectId': effectId,
        'version': version,
        'formatKey': formatKey,
        'path': path,
        'sizeBytes': sizeBytes,
        'sha256': sha256,
        'lastAccessedAt': lastAccessedAt,
        'createdAt': createdAt,
        'inUse': inUse,
        'pinned': pinned,
      };

  factory EffectsCacheEntry.fromMap(Map<String, dynamic> map) => EffectsCacheEntry(
        key: map['key'].toString(),
        effectId: map['effectId'].toString(),
        version: _toInt(map['version']),
        formatKey: map['formatKey'].toString(),
        path: map['path'].toString(),
        sizeBytes: _toInt(map['sizeBytes']),
        sha256: (map['sha256'] ?? '').toString(),
        lastAccessedAt: _toInt(map['lastAccessedAt']),
        createdAt: _toInt(map['createdAt']),
        inUse: map['inUse'] == true,
        pinned: map['pinned'] == true,
      );
}

class EffectsCacheStats {
  final int totalBytes;
  final int fileCount;
  final int effectCount;
  const EffectsCacheStats(this.totalBytes, this.fileCount, this.effectCount);
}

class EffectsException implements Exception {
  final String code;
  final String message;
  const EffectsException(this.code, [this.message = '']);
  @override
  String toString() => 'EffectsException($code): $message';
}

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}
