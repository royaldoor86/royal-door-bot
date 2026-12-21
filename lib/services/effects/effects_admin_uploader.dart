// lib/services/effects/effects_admin_uploader.dart
import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';

import 'effects_admin_service.dart';
import 'effects_manifest.dart';

class EffectsAdminUploader {
  EffectsAdminUploader._();
  static final EffectsAdminUploader instance = EffectsAdminUploader._();

  Future<File> compressImage(File input,
      {int quality = 82, int maxWidth = 1080, int maxHeight = 1080}) async {
    final out = await FlutterImageCompress.compressAndGetFile(
      input.absolute.path,
      '${(await getTemporaryDirectory()).path}/eff_${DateTime.now().millisecondsSinceEpoch}.jpg',
      quality: quality,
      minWidth: maxWidth,
      minHeight: maxHeight,
    );
    return File(out?.path ?? input.path);
  }

  Future<File> compressVideo(File input,
      {VideoQuality quality = VideoQuality.MediumQuality}) async {
    final media = await VideoCompress.compressVideo(
      input.path,
      quality: quality,
      deleteOrigin: false,
      includeAudio: true,
    );
    if (media == null || media.file == null) return input;
    return File(media.file!.path);
  }

  Future<EffectFormatAsset> upload({
    required String effectId,
    required int version,
    required File file,
    required String formatKey,
    required String mimeType,
    bool isVideo = false,
    bool compress = true,
    bool hasAlpha = false,
    String codec = '',
    int? width,
    int? height,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) async {
    var target = file;
    if (compress) {
      target = isVideo
          ? await compressVideo(file)
          : await compressImage(file);
    }
    return EffectsAdminService.instance.uploadAsset(
      effectId: effectId,
      version: version,
      formatKey: formatKey,
      file: target,
      mimeType: mimeType,
      hasAlpha: hasAlpha,
      codec: codec,
      width: width,
      height: height,
      durationMs: durationMs,
      onProgress: onProgress,
    );
  }

  Future<void> publish({
    required String effectId,
    required int version,
    required Map<String, EffectFormatAsset> formats,
    List<String>? fallbackOrder,
    bool isActive = true,
    String kind = 'gift',
    Map<String, dynamic> extra = const {},
  }) {
    return EffectsAdminService.instance.publishManifest(
      effectId: effectId,
      version: version,
      formats: formats,
      fallbackOrder: fallbackOrder,
      isActive: isActive,
      kind: kind,
      extra: extra,
    );
  }
}
