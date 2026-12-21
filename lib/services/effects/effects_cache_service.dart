// lib/services/effects/effects_cache_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'effects_manifest.dart';
import 'effects_settings_service.dart';

class EffectsCacheService {
  EffectsCacheService._();
  static final EffectsCacheService instance = EffectsCacheService._();

  Directory? _root;
  final Map<String, EffectsCacheEntry> _entries = {};
  final Set<String> _inUse = {};
  bool _loaded = false;

  Future<Directory> _dir() async {
    if (_root != null) return _root!;
    final base = await getApplicationSupportDirectory();
    _root = Directory(p.join(base.path, 'effects_cache'));
    await _root!.create(recursive: true);
    return _root!;
  }

  Future<File> _indexFile() async => File(p.join((await _dir()).path, 'index.json'));

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _indexFile();
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString());
        if (raw is Map) {
          raw.forEach((k, v) {
            if (v is Map) {
              final e = EffectsCacheEntry.fromMap(Map<String, dynamic>.from(v.cast<dynamic, dynamic>()));
              _entries[e.key] = e;
            }
          });
        }
      }
    } catch (_) {}
    // تنظيف الإدخالات التي لم يعد ملفها موجوداً
    final dead = _entries.values.where((e) => !File(e.path).existsSync()).map((e) => e.key).toList();
    for (final k in dead) {
      _entries.remove(k);
    }
    if (dead.isNotEmpty) await _saveIndex();
  }

  Future<void> _saveIndex() async {
    try {
      final f = await _indexFile();
      await f.writeAsString(jsonEncode(_entries.map((k, v) => MapEntry(k, v.toMap()))));
    } catch (_) {}
  }

  String cacheKey(EffectRequest req, EffectFormatAsset asset) {
    final raw = '${req.effectId ?? 'legacy'}|${req.effectVersion ?? 'latest'}|${asset.formatKey}|${asset.sha256.isNotEmpty ? asset.sha256.substring(0, 12) : asset.sizeBytes}';
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
  }

  Future<EffectsCacheEntry?> getEntry(String key) async {
    await _ensureLoaded();
    return _entries[key];
  }

  Future<File?> getCachedFile(String key, {bool verifySha = false}) async {
    await _ensureLoaded();
    final e = _entries[key];
    if (e == null) return null;
    final file = File(e.path);
    if (!await file.exists()) {
      _entries.remove(key);
      await _saveIndex();
      return null;
    }
    if (e.sizeBytes > 0 && await file.length() != e.sizeBytes) {
      await file.delete();
      _entries.remove(key);
      await _saveIndex();
      return null;
    }
    if (verifySha && e.sha256.isNotEmpty) {
      final actual = await sha256File(file);
      if (actual != e.sha256) {
        await file.delete();
        _entries.remove(key);
        await _saveIndex();
        return null;
      }
    }
    touch(key);
    return file;
  }

  void touch(String key) {
    final e = _entries[key];
    if (e != null) {
      e.lastAccessedAt = DateTime.now().millisecondsSinceEpoch;
      _saveIndex();
    }
  }

  void markInUse(String key) {
    _inUse.add(key);
    final e = _entries[key];
    if (e != null) e.inUse = true;
  }

  void releaseInUse(String key) {
    _inUse.remove(key);
    final e = _entries[key];
    if (e != null) e.inUse = false;
    _saveIndex();
  }

  bool isInUse(String key) => _inUse.contains(key);

  Future<EffectsCacheEntry> commitDownload({
    required String key,
    required String effectId,
    required int version,
    required String formatKey,
    required File downloadedFile,
    required int sizeBytes,
    required String sha256,
  }) async {
    await _ensureLoaded();
    final dir = await _dir();
    final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    final ext = p.extension(downloadedFile.path);
    final finalPath = p.join(dir.path, '$safe$ext');
    final finalFile = File(finalPath);
    if (await finalFile.exists()) await finalFile.delete();
    await downloadedFile.rename(finalPath);
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = EffectsCacheEntry(
      key: key,
      effectId: effectId,
      version: version,
      formatKey: formatKey,
      path: finalPath,
      sizeBytes: sizeBytes > 0 ? sizeBytes : await finalFile.length(),
      sha256: sha256,
      lastAccessedAt: now,
      createdAt: now,
    );
    _entries[key] = entry;
    await _saveIndex();
    await evictIfNeeded(protectedKey: key);
    return entry;
  }

  Future<void> evictIfNeeded({String? protectedKey}) async {
    await _ensureLoaded();
    final maxBytes = EffectsSettingsService.instance.settings.maxCacheBytes;
    var total = _entries.values.fold<int>(0, (s, e) => s + e.sizeBytes);
    if (total <= maxBytes) return;
    final candidates = _entries.values
        .where((e) => e.key != protectedKey && !_inUse.contains(e.key) && !e.pinned && !e.inUse)
        .toList()
      ..sort((a, b) => a.lastAccessedAt.compareTo(b.lastAccessedAt));
    for (final e in candidates) {
      if (total <= maxBytes) break;
      try {
        final f = File(e.path);
        if (await f.exists()) {
          total -= await f.length();
          await f.delete();
        }
      } catch (_) {}
      _entries.remove(e.key);
    }
    await _saveIndex();
  }

  Future<EffectsCacheStats> stats() async {
    await _ensureLoaded();
    var bytes = 0;
    final effects = <String>{};
    for (final e in _entries.values) {
      bytes += e.sizeBytes;
      effects.add(e.effectId);
    }
    return EffectsCacheStats(bytes, _entries.length, effects.length);
  }

  Future<int> clearAll() async {
    await _ensureLoaded();
    var removed = 0;
    for (final e in _entries.values.toList()) {
      try {
        final f = File(e.path);
        if (await f.exists()) {
          await f.delete();
          removed++;
        }
      } catch (_) {}
      // احذف ملفات .part المرتبطة
      try {
        final part = File('${e.path}.part');
        if (await part.exists()) await part.delete();
      } catch (_) {}
    }
    _entries.clear();
    _inUse.clear();
    await _saveIndex();
    return removed;
  }

  Future<String> sha256File(File file) async {
    final collector = _DigestCollector();
    final sink = sha256.startChunkedConversion(collector);
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return collector.value?.toString() ?? '';
  }
}

class _DigestCollector implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
