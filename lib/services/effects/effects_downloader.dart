// lib/services/effects/effects_downloader.dart
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'effects_manifest.dart';
import 'effects_settings_service.dart';

class EffectsDownloader {
  EffectsDownloader._();
  static final EffectsDownloader instance = EffectsDownloader._();

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 120),
    sendTimeout: const Duration(seconds: 30),
  ));
  final Map<String, Future<File>> _inflight = {};
  Directory? _downloadDir;

  Future<Directory> _dir() async {
    if (_downloadDir != null) return _downloadDir!;
    final base = await getApplicationSupportDirectory();
    _downloadDir = Directory(p.join(base.path, 'effects_cache', '.downloads'));
    await _downloadDir!.create(recursive: true);
    return _downloadDir!;
  }

  Future<bool> canDownload({bool forPreload = false}) async {
    try {
      final results = await Connectivity().checkConnectivity();
      final hasNetwork = results.isNotEmpty &&
          results.any((r) => r != ConnectivityResult.none);
      if (!hasNetwork) return false;
      final wifi = results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
      final settings = EffectsSettingsService.instance.settings;
      if (forPreload) {
        if (wifi) return settings.preloadOnWifi;
        return settings.preloadOnMobile;
      }
      if (wifi) return true;
      return settings.allowOnDemandMobile;
    } catch (_) {
      return true;
    }
  }

  String _extFor(EffectFormatAsset asset) {
    if (asset.storagePath.isNotEmpty) {
      final e = p.extension(asset.storagePath).toLowerCase();
      if (e.isNotEmpty && e.length <= 6) return e;
    }
    if (asset.downloadUrl.isNotEmpty) {
      final clean = asset.downloadUrl.split('?').first;
      final e = p.extension(clean).toLowerCase();
      if (e.isNotEmpty && e.length <= 6) return e;
    }
    if (asset.mimeType.contains('webm')) return '.webm';
    if (asset.mimeType.contains('mp4')) return '.mp4';
    if (asset.mimeType.contains('gif')) return '.gif';
    if (asset.mimeType.contains('webp')) return '.webp';
    if (asset.mimeType.contains('png')) return '.png';
    if (asset.mimeType.contains('jpeg') || asset.mimeType.contains('jpg')) return '.jpg';
    if (asset.mimeType.contains('json')) return '.json';
    return '.bin';
  }

  Future<File> download(
    EffectFormatAsset asset, {
    required String cacheKey,
    void Function(double progress)? onProgress,
    bool forPreload = false,
  }) {
    final existing = _inflight[cacheKey];
    if (existing != null) return existing;
    final future = _download(asset, cacheKey, onProgress, forPreload)
        .whenComplete(() => _inflight.remove(cacheKey));
    _inflight[cacheKey] = future;
    return future;
  }

  Future<File> _download(
    EffectFormatAsset asset,
    String cacheKey,
    void Function(double progress)? onProgress,
    bool forPreload,
  ) async {
    if (!await canDownload(forPreload: forPreload)) {
      throw const EffectsException('no_network', 'لا يوجد اتصال مناسب للتحميل');
    }
    if (asset.downloadUrl.isEmpty && asset.storagePath.isEmpty) {
      throw const EffectsException('missing_url', 'لا يوجد رابط للملف');
    }

    final dir = await _dir();
    final ext = _extFor(asset);
    final finalName = '$cacheKey$ext';
    final partFile = File(p.join(dir.path, '$finalName.part'));
    final outFile = File(p.join(dir.path, finalName));
    if (await outFile.exists()) return outFile;

    var attempt = 0;
    Object? lastError;
    while (attempt < 3) {
      attempt++;
      try {
        await _downloadOnce(asset, partFile, outFile, onProgress);
        return outFile;
      } catch (e) {
        lastError = e;
        if (attempt < 3) {
          await Future.delayed(Duration(milliseconds: 500 * attempt));
        }
      }
    }
    throw EffectsException('download_failed', lastError?.toString() ?? '');
  }

  Future<void> _downloadOnce(
    EffectFormatAsset asset,
    File partFile,
    File outFile,
    void Function(double progress)? onProgress,
  ) async {
    final existing = await partFile.exists() ? await partFile.length() : 0;
    final headers = <String, String>{};
    if (existing > 0) headers['Range'] = 'bytes=$existing-';

    final response = await _dio.get<ResponseBody>(
      asset.downloadUrl,
      options: Options(
        responseType: ResponseType.stream,
        headers: headers,
        followRedirects: true,
      ),
    );
    final status = response.statusCode ?? 0;
    final raf = await partFile.open(mode: existing > 0 && status == 206
        ? FileMode.writeOnlyAppend
        : FileMode.write);
    try {
      var received = existing > 0 && status == 206 ? existing : 0;
      final contentLength = int.tryParse(
              response.headers.value('content-length') ?? '') ??
          asset.sizeBytes;
      final total = status == 206 && contentLength > 0
          ? existing + contentLength
          : (asset.sizeBytes > 0 ? asset.sizeBytes : contentLength);
      await for (final chunk in response.data!.stream) {
        await raf.writeFrom(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call((received / total).clamp(0.0, 1.0));
      }
      await raf.flush();
      await raf.close();
    } catch (e) {
      await raf.close();
      rethrow;
    }
    if (await partFile.exists()) {
      if (await outFile.exists()) await outFile.delete();
      await partFile.rename(outFile.path);
    }
  }
}
