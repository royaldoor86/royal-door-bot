// lib/services/effects/effects_admin_service.dart
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'effects_manifest.dart';

class EffectsAdminService {
  EffectsAdminService._();
  static final EffectsAdminService instance = EffectsAdminService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final DatabaseReference _rtdb = FirebaseDatabase.instance.ref('effects_manifest');

  Future<String> sha256File(File file) async {
    final collector = _HashCollector();
    final sink = sha256.startChunkedConversion(collector);
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return collector.value?.toString() ?? '';
  }

  Future<EffectFormatAsset> uploadAsset({
    required String effectId,
    required int version,
    required String formatKey,
    required File file,
    required String mimeType,
    String? storagePath,
    bool hasAlpha = false,
    String codec = '',
    int? width,
    int? height,
    int? durationMs,
    String quality = 'md',
    void Function(double progress)? onProgress,
  }) async {
    final path = storagePath ??
        'effects/$effectId/v$version/${formatKey}_${DateTime.now().millisecondsSinceEpoch}';
    final ref = _storage.ref(path);
    final task = ref.putFile(
      file,
      SettableMetadata(contentType: mimeType, customMetadata: {
        'effectId': effectId,
        'version': version.toString(),
        'formatKey': formatKey,
      }),
    );
    task.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) onProgress?.call(s.bytesTransferred / s.totalBytes);
    });
    final snap = await task;
    final url = await snap.ref.getDownloadURL();
    final size = await file.length();
    final hash = await sha256File(file);
    return EffectFormatAsset(
      formatKey: formatKey,
      storagePath: snap.ref.fullPath,
      downloadUrl: url,
      mimeType: mimeType,
      codec: codec,
      width: width ?? 0,
      height: height ?? 0,
      durationMs: durationMs ?? 0,
      sizeBytes: size,
      sha256: hash,
      hasAlpha: hasAlpha,
      quality: quality,
    );
  }

  Future<void> publishManifest({
    required String effectId,
    required int version,
    required Map<String, EffectFormatAsset> formats,
    List<String>? fallbackOrder,
    bool isActive = true,
    String kind = 'gift',
    Map<String, dynamic> extra = const {},
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final versionMap = <String, dynamic>{
      'version': version,
      'minAppVersion': 1,
      'formats': formats.map((k, v) => MapEntry(k, v.toMap())),
      'fallbackOrder': fallbackOrder ?? formats.keys.toList(),
      'createdAt': now,
    };
    final manifest = {
      'effectId': effectId,
      'currentVersion': version,
      'updatedAt': now,
      'versions': {version.toString(): versionMap},
      'source': 'admin',
    };

    await _db.collection('effects').doc(effectId).set({
      'id': effectId,
      'kind': kind,
      'isActive': isActive,
      'currentVersion': version,
      'manifest': manifest,
      'formats': formats.map((k, v) => MapEntry(k, v.toMap())),
      'updatedAt': FieldValue.serverTimestamp(),
      ...extra,
    }, SetOptions(merge: true));

    try {
      await _rtdb.child(effectId).set(manifest);
    } catch (_) {
      // RTDB قد يكون للقراءة فقط من العميل؛ Firestore fallback يكفي
    }
  }

  Future<void> incrementStat(String effectId, String field,
      {int amount = 1}) async {
    try {
      await _db.collection('effect_stats').doc(effectId).set({
        field: FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<List<EffectsAdminStat>> fetchStats({int limit = 100}) async {
    final effectsSnap =
        await _db.collection('effects').limit(limit).get();
    final statsSnap = await _db.collection('effect_stats').get();
    final statsById = <String, Map<String, dynamic>>{
      for (final d in statsSnap.docs) d.id: d.data(),
    };
    final out = <EffectsAdminStat>[];
    for (final doc in effectsSnap.docs) {
      final data = doc.data();
      var bytes = 0;
      final formats = data['formats'];
      if (formats is Map) {
        formats.forEach((_, v) {
          if (v is Map) {
            bytes += (v['sizeBytes'] as num?)?.toInt() ?? 0;
          }
        });
      }
      final st = statsById[doc.id] ?? const <String, dynamic>{};
      out.add(EffectsAdminStat(
        effectId: doc.id,
        kind: data['kind']?.toString() ?? '',
        version: (data['currentVersion'] as num?)?.toInt() ?? 1,
        sizeBytes: bytes,
        isActive: data['isActive'] == true,
        downloads: (st['downloadCount'] as num?)?.toInt() ?? 0,
        plays: (st['playCount'] as num?)?.toInt() ?? 0,
        failures: (st['failedCount'] as num?)?.toInt() ?? 0,
      ));
    }
    out.sort((a, b) => b.downloads.compareTo(a.downloads));
    return out;
  }
}

class EffectsAdminStat {
  final String effectId;
  final String kind;
  final int version;
  final int sizeBytes;
  final bool isActive;
  final int downloads;
  final int plays;
  final int failures;

  const EffectsAdminStat({
    required this.effectId,
    required this.kind,
    required this.version,
    required this.sizeBytes,
    required this.isActive,
    required this.downloads,
    required this.plays,
    required this.failures,
  });
}

class _HashCollector implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
