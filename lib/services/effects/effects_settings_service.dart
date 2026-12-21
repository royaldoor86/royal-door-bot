// lib/services/effects/effects_settings_service.dart
import 'package:shared_preferences/shared_preferences.dart';

class EffectsSettings {
  final bool enabled;
  final bool preloadOnWifi;
  final bool preloadOnMobile;
  final bool allowOnDemandMobile;
  final bool preferLowData;
  final int maxCacheMb;

  const EffectsSettings({
    this.enabled = true,
    this.preloadOnWifi = true,
    this.preloadOnMobile = false,
    this.allowOnDemandMobile = true,
    this.preferLowData = false,
    this.maxCacheMb = 512,
  });

  int get maxCacheBytes => maxCacheMb * 1024 * 1024;

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'preloadOnWifi': preloadOnWifi,
        'preloadOnMobile': preloadOnMobile,
        'allowOnDemandMobile': allowOnDemandMobile,
        'preferLowData': preferLowData,
        'maxCacheMb': maxCacheMb,
      };
}

class EffectsSettingsService {
  EffectsSettingsService._();
  static final EffectsSettingsService instance = EffectsSettingsService._();

  static const _kEnabled = 'effects_enabled';
  static const _kPreloadWifi = 'effects_preload_wifi';
  static const _kPreloadMobile = 'effects_preload_mobile';
  static const _kOnDemandMobile = 'effects_on_demand_mobile';
  static const _kLowData = 'effects_prefer_low_data';
  static const _kMaxCacheMb = 'effects_max_cache_mb';

  EffectsSettings _settings = const EffectsSettings();
  EffectsSettings get settings => _settings;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _settings = EffectsSettings(
      enabled: p.getBool(_kEnabled) ?? true,
      preloadOnWifi: p.getBool(_kPreloadWifi) ?? true,
      preloadOnMobile: p.getBool(_kPreloadMobile) ?? false,
      allowOnDemandMobile: p.getBool(_kOnDemandMobile) ?? true,
      preferLowData: p.getBool(_kLowData) ?? false,
      maxCacheMb: p.getInt(_kMaxCacheMb) ?? 512,
    );
  }

  Future<void> save(EffectsSettings s) async {
    _settings = s;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, s.enabled);
    await p.setBool(_kPreloadWifi, s.preloadOnWifi);
    await p.setBool(_kPreloadMobile, s.preloadOnMobile);
    await p.setBool(_kOnDemandMobile, s.allowOnDemandMobile);
    await p.setBool(_kLowData, s.preferLowData);
    await p.setInt(_kMaxCacheMb, s.maxCacheMb);
  }

  Future<void> update({
    bool? enabled,
    bool? preloadOnWifi,
    bool? preloadOnMobile,
    bool? allowOnDemandMobile,
    bool? preferLowData,
    int? maxCacheMb,
  }) async {
    await save(EffectsSettings(
      enabled: enabled ?? _settings.enabled,
      preloadOnWifi: preloadOnWifi ?? _settings.preloadOnWifi,
      preloadOnMobile: preloadOnMobile ?? _settings.preloadOnMobile,
      allowOnDemandMobile: allowOnDemandMobile ?? _settings.allowOnDemandMobile,
      preferLowData: preferLowData ?? _settings.preferLowData,
      maxCacheMb: maxCacheMb ?? _settings.maxCacheMb,
    ));
  }
}
