import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/services/effects/effects_cache_service.dart';
import 'package:royaldoor/services/effects/effects_coordinator.dart';
import 'package:royaldoor/services/effects/effects_format_selector.dart';
import 'package:royaldoor/services/effects/effects_manifest.dart';
import 'package:royaldoor/services/effects/effects_settings_service.dart';

void main() {
  test('manifest parsing selects requested version and video format', () {
    final manifest = EffectsManifest.fromMap('gift_gold', {
      'currentVersion': 2,
      'versions': {
        '2': {
          'version': 2,
          'fallbackOrder': ['hd', 'poster'],
          'formats': {
            'hd': {
              'formatKey': 'hd',
              'downloadUrl': 'https://example.com/gold.mp4',
              'mimeType': 'video/mp4',
              'sizeBytes': 2048,
            },
            'poster': {
              'formatKey': 'poster',
              'downloadUrl': 'https://example.com/gold.jpg',
              'mimeType': 'image/jpeg',
              'sizeBytes': 128,
            },
          },
        },
        '1': {
          'version': 1,
          'formats': {
            'poster': {
              'formatKey': 'poster',
              'downloadUrl': 'https://example.com/old.jpg',
              'mimeType': 'image/jpeg',
            },
          },
        },
      },
    });

    const request = EffectRequest(
      effectId: 'gift_gold',
      effectVersion: 2,
      kind: 'gift',
      fallbackVideoUrl: 'https://legacy.example.com/gold.mp4',
      raw: {'giftType': 'video'},
    );

    final version = manifest.version(request.effectVersion);
    expect(version, isNotNull);
    expect(version!.version, 2);
    final asset = EffectsFormatSelector.select(version, wantVideo: true);
    expect(asset, isNotNull);
    expect(asset!.formatKey, 'hd');
    expect(asset.isVideo, isTrue);
  });

  test('cache key is stable and filesystem safe', () {
    const asset = EffectFormatAsset(
      formatKey: 'hd',
      downloadUrl: 'https://example.com/a.mp4',
      mimeType: 'video/mp4',
      sizeBytes: 10,
      sha256: 'abcdef1234567890',
    );
    const request = EffectRequest(effectId: 'gift/gold', effectVersion: 3, kind: 'gift');
    final key = EffectsCacheService.instance.cacheKey(request, asset);
    expect(key, contains('gift_gold'));
    expect(key, isNot(contains('|')));
    expect(key, isNot(contains('/')));
  });

  test('event dedupe marks only once', () {
    final coordinator = EffectsCoordinator.instance;
    const eventId = 'evt_unit_test_1';
    expect(coordinator.isDuplicateEvent(eventId), isFalse);
    coordinator.markEventPlayed(eventId);
    expect(coordinator.isDuplicateEvent(eventId), isTrue);
    expect(coordinator.isDuplicateEvent('evt_unit_test_2'), isFalse);
  });

  test('default effects settings are sane', () {
    final settings = EffectsSettingsService.instance.settings;
    expect(settings.enabled, isTrue);
    expect(settings.preloadOnWifi, isTrue);
    expect(settings.preloadOnMobile, isFalse);
    expect(settings.maxCacheBytes, 512 * 1024 * 1024);
  });

  test('format asset detects lottie and animated media', () {
    const lottie = EffectFormatAsset(
      formatKey: 'lottie',
      downloadUrl: 'https://example.com/effect.json',
      mimeType: 'application/json',
    );
    const gif = EffectFormatAsset(
      formatKey: 'animated',
      downloadUrl: 'https://example.com/effect.gif',
      mimeType: 'image/gif',
    );
    expect(lottie.isLottie, isTrue);
    expect(gif.isAnimatedImage, isTrue);
    expect(gif.isVideo, isFalse);
  });
}
