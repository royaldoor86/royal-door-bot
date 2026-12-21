// lib/services/effects/effects_manifest_service.dart
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'effects_manifest.dart';
import 'effects_settings_service.dart';

class EffectsManifestService {
  EffectsManifestService._();
  static final EffectsManifestService instance = EffectsManifestService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final DatabaseReference _rtdb = FirebaseDatabase.instance.ref('effects_manifest');
  final Map<String, EffectsManifest> _memory = {};

  static String _prefKey(String id) => 'effects_manifest_$id';

  Future<EffectsManifest?> getManifest(String effectId,
      {int? version, bool forceRefresh = false}) async {
    if (effectId.isEmpty) return null;
    if (!forceRefresh && _memory.containsKey(effectId)) {
      final m = _memory[effectId]!;
      if (version == null || m.versions.containsKey(version)) return m;
    }

    EffectsManifest? manifest;
    // 1) Realtime Database — المصدر السريع للـ manifest
    try {
      final snap = await _rtdb.child(effectId).get();
      final data = snap.value;
      if (data is Map) {
        manifest = EffectsManifest.fromMap(
            effectId,
            Map<String, dynamic>.from(
                _normalizeMap(data.cast<dynamic, dynamic>())),
            source: 'rtdb');
      }
    } catch (_) {}

    // 2) Firestore fallback / metadata
    if (manifest == null || manifest.versions.isEmpty) {
      try {
        final doc = await _db.collection('effects').doc(effectId).get();
        if (doc.exists) {
          final data = doc.data()!;
          final embedded = data['manifest'];
          if (embedded is Map) {
            manifest = EffectsManifest.fromMap(
                effectId,
                Map<String, dynamic>.from(
                    _normalizeMap(embedded.cast<dynamic, dynamic>())),
                source: 'firestore');
          } else {
            manifest = _manifestFromEffectDoc(effectId, data);
          }
        }
      } catch (_) {}
    }

    if (manifest == null) {
      // 3) آخر نسخة محلية
      try {
        final p = await SharedPreferences.getInstance();
        final raw = p.getString(_prefKey(effectId));
        if (raw != null && raw.isNotEmpty) {
          manifest = EffectsManifest.fromMap(
              effectId, jsonDecode(raw) as Map<String, dynamic>,
              source: 'cache');
        }
      } catch (_) {}
    }

    if (manifest != null) {
      _memory[effectId] = manifest;
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString(_prefKey(effectId), jsonEncode(manifest.toMap()));
      } catch (_) {}
    }
    if (manifest != null && version != null && !manifest.versions.containsKey(version)) {
      // لا نرفض: نستخدم currentVersion كـ fallback في version()
    }
    return manifest;
  }

  EffectsManifest? _manifestFromEffectDoc(String effectId, Map<String, dynamic> data) {
    final v = _toInt(data['currentVersion'] ?? data['version'] ?? 1);
    final formatsRaw = data['formats'];
    if (formatsRaw is! Map) return null;
    return EffectsManifest.fromMap(effectId, {
      'currentVersion': v,
      'versions': {
        v.toString(): {'version': v, 'formats': formatsRaw}
      }
    }, source: 'firestore-doc');
  }

  EffectSelection? selectAsset(EffectsManifest manifest, EffectRequest request) {
    final ver = manifest.version(request.effectVersion) ??
        manifest.versions[manifest.currentVersion];
    if (ver == null || ver.formats.isEmpty) return null;

    final wantVideo = _wantsVideo(request);
    final wantLottie = _wantsLottie(request);
    final candidates = ver.formats.values.where((a) {
      if (wantVideo) return a.isVideo;
      if (wantLottie) return a.isLottie;
      return true;
    }).toList();
    if (candidates.isEmpty) {
      // fallback لأي صيغة متاحة
      candidates.addAll(ver.formats.values);
    }
    if (candidates.isEmpty) return null;

    EffectFormatAsset pick;
    final lowData = _preferLowData(request);
    if (lowData) {
      pick = candidates.reduce((a, b) => a.sizeBytes <= b.sizeBytes ? a : b);
    } else {
      // فضّل fallbackOrder ثم mp4 ثم الأصغر
      final order = ver.fallbackOrder;
      pick = candidates.first;
      for (final key in order) {
        EffectFormatAsset? found;
        for (final a in candidates) {
          if (a.formatKey == key) { found = a; break; }
        }
        if (found != null) {
          pick = found;
          break;
        }
      }
      if (wantVideo && pick.mimeType != 'video/mp4' && !pick.formatKey.contains('mp4')) {
        for (final a in candidates) {
          if (a.mimeType == 'video/mp4' || a.formatKey.contains('mp4')) { pick = a; break; }
        }
      }
      if (!wantVideo && !wantLottie) {
        final nonVideo = candidates.where((a) => !a.isVideo).toList();
        if (nonVideo.isNotEmpty) {
          pick = nonVideo.reduce((a, b) => a.sizeBytes <= b.sizeBytes ? a : b);
        }
      }
    }
    return EffectSelection(pick, ver.version, wantVideo ? 'video' : (wantLottie ? 'lottie' : 'image'));
  }

  bool _wantsVideo(EffectRequest r) {
    final t = (r.raw['giftType'] ?? r.raw['type'] ?? r.kind).toString().toLowerCase();
    if (t == 'video') return true;
    if (r.fallbackVideoUrl.isNotEmpty) return true;
    final img = r.fallbackImageUrl.toLowerCase().split('?').first;
    return img.endsWith('.mp4') || img.endsWith('.mov') || img.endsWith('.webm');
  }

  bool _wantsLottie(EffectRequest r) {
    final url = (r.fallbackImageUrl.isNotEmpty ? r.fallbackImageUrl : r.fallbackVideoUrl).toLowerCase();
    return url.contains('.json') || r.raw['lottieUrl'] != null;
  }

  bool _preferLowData(EffectRequest r) {
    return EffectsSettingsService.instance.settings.preferLowData ||
        r.raw['preferLowData'] == true;
  }

  Map<String, dynamic> _normalizeMap(Map<dynamic, dynamic> m) {
    final out = <String, dynamic>{};
    m.forEach((k, v) {
      if (v is Map) {
        out[k.toString()] = _normalizeMap(v.cast<dynamic, dynamic>());
      } else if (v is List) {
        out[k.toString()] = v;
      } else {
        out[k.toString()] = v;
      }
    });
    return out;
  }

  int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }
}
