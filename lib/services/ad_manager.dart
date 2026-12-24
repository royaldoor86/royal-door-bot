import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';

class AdManager {
  static final AdManager _instance = AdManager._internal();
  factory AdManager() => _instance;
  AdManager._internal();

  RewardedAd? _rewardedAd;
  InterstitialAd? _interstitialAd;
  AppOpenAd? _appOpenAd;
  bool _isLoading = false;
  bool _isInterstitialLoading = false;
  bool _isAppOpenAdLoading = false;
  bool _isFullscreenAdShowing = false;
  bool _consentReady = false;
  bool _sdkReady = false;
  bool _personalizedAdsAllowed = false;
  Future<void>? _initFuture;

  // معرفات إعلان Mobile (Android/iOS)
  final String _mobileNativeAdUnitId = 'ca-app-pub-1646604112484796/2870722799';
  final String _mobileRewardedAdUnitId = 'ca-app-pub-1646604112484796/3748690193';
  final String _mobileBannerAdUnitId = 'ca-app-pub-1646604112484796/8234730111';
  final String _mobileInterstitialAdUnitId = 'ca-app-pub-1646604112484796/6888974371';
  final String _mobileAppOpenAdUnitId = 'ca-app-pub-1646604112484796/1805053132';

  String get _nativeAdUnitId => _mobileNativeAdUnitId;
  String get _rewardedAdUnitId => _mobileRewardedAdUnitId;
  String get _bannerAdUnitId => _mobileBannerAdUnitId;
  String get _interstitialAdUnitId => _mobileInterstitialAdUnitId;
  String get _appOpenAdUnitId => _mobileAppOpenAdUnitId;

  final StreamController<bool> _adStatusController =
      StreamController<bool>.broadcast();
  Stream<bool> get adStatusStream => _adStatusController.stream;

  AdRequest _adRequest() => AdRequest(
        nonPersonalizedAds: !_personalizedAdsAllowed,
      );

  int _loadAttempts = 0;

  bool get isLoaded => _rewardedAd != null;
  bool get isLoading => _isLoading;

  void reset() {
    _rewardedAd?.dispose();
    _interstitialAd?.dispose();
    _appOpenAd?.dispose();
    _rewardedAd = null;
    _interstitialAd = null;
    _appOpenAd = null;
    _isLoading = false;
    _isInterstitialLoading = false;
    _isAppOpenAdLoading = false;
    _isFullscreenAdShowing = false;
    _consentReady = false;
    _sdkReady = false;
    _personalizedAdsAllowed = false;
    _loadAttempts = 0;
    _initFuture = null;
    debugPrint("AdManager: Reset for new user");
  }

  Future<void> init() {
    return _initFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    if (kIsWeb) {
      _consentReady = true;
      _sdkReady = true;
      _personalizedAdsAllowed = true;
      debugPrint("AdManager: Web platform detected - using AdSense instead of AdMob");
      return;
    }

    if (_consentReady) return;

    debugPrint("AdManager: Starting initialization...");
    try {
      await _requestConsent();
      await MobileAds.instance.initialize();
      _sdkReady = true;
      _consentReady = true;
      debugPrint("AdManager: SDK Initialized successfully");
      
      loadRewardedAd();
      loadAppOpenAd();
    } catch (e) {
      debugPrint("AdManager: Initialization error: $e");
      // Even if consent fails, try to set sdkReady so we can attempt loading ads
      _sdkReady = true;
      _consentReady = true;
      loadRewardedAd();
    }
  }

  Future<void> _requestConsent() async {
    final completer = Completer<void>();
    
    // Safety timeout for consent form
    Timer(const Duration(seconds: 8), () {
      if (!completer.isCompleted) {
        debugPrint("AdManager: Consent request timed out, continuing...");
        _personalizedAdsAllowed = false;
        completer.complete();
      }
    });

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        if (completer.isCompleted) return;
        try {
          await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
          _personalizedAdsAllowed = await ConsentInformation.instance.canRequestAds();
        } catch (e) {
          debugPrint("AdManager: Consent form error: $e");
        }
        if (!completer.isCompleted) completer.complete();
      },
      (error) {
        if (completer.isCompleted) return;
        debugPrint("AdManager: Consent info update failed: ${error.message}");
        _personalizedAdsAllowed = false;
        completer.complete();
      },
    );
    await completer.future;
  }

  void loadAppOpenAd() {
    if (kIsWeb) return;
    if (_isAppOpenAdLoading || _appOpenAd != null) return;
    _isAppOpenAdLoading = true;

    AppOpenAd.load(
      adUnitId: _appOpenAdUnitId,
      request: _adRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpenAd = ad;
          _isAppOpenAdLoading = false;
        },
        onAdFailedToLoad: (error) {
          _isAppOpenAdLoading = false;
          debugPrint('AppOpenAd failed to load: $error');
        },
      ),
    );
  }

  void showAppOpenAdIfAvailable() {
    if (_isFullscreenAdShowing) return;

    final ad = _appOpenAd;
    if (ad == null) {
      loadAppOpenAd();
      return;
    }

    _appOpenAd = null;
    _isFullscreenAdShowing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isFullscreenAdShowing = false;
        loadAppOpenAd();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isFullscreenAdShowing = false;
        debugPrint('AppOpenAd failed to show: $error');
        loadAppOpenAd();
      },
    );
    ad.show();
  }

  void loadInterstitialAd() {
    if (kIsWeb) return;
    if (_isInterstitialLoading || _interstitialAd != null) return;
    _isInterstitialLoading = true;

    InterstitialAd.load(
      adUnitId: _interstitialAdUnitId,
      request: _adRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
          _isInterstitialLoading = false;
          _interstitialAd!.fullScreenContentCallback =
              FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              _interstitialAd = null;
              _isFullscreenAdShowing = false;
              loadInterstitialAd();
            },
            onAdFailedToShowFullScreenContent: (ad, error) {
              ad.dispose();
              _interstitialAd = null;
              _isFullscreenAdShowing = false;
              loadInterstitialAd();
            },
          );
        },
        onAdFailedToLoad: (err) {
          _isInterstitialLoading = false;
          _interstitialAd = null;
        },
      ),
    );
  }

  void showInterstitialAd() {
    final ad = _interstitialAd;
    if (ad != null && !_isFullscreenAdShowing) {
      _interstitialAd = null;
      _isFullscreenAdShowing = true;
      ad.show();
    } else {
      loadInterstitialAd();
    }
  }

  void showOfferWall() {
    debugPrint("AdManager: Opening OfferWall...");
  }

  NativeAd getNativeAd(
      {required void Function() onAdLoaded,
      required void Function(LoadAdError) onAdFailed}) {
    return NativeAd(
      adUnitId: _nativeAdUnitId,
      factoryId: 'listTile',
      request: _adRequest(),
      listener: NativeAdListener(
        onAdLoaded: (ad) => onAdLoaded(),
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          onAdFailed(error);
        },
      ),
    )..load();
  }

  BannerAd getBannerAd({required AdSize size, VoidCallback? onAdLoaded}) {
    return BannerAd(
      adUnitId: _bannerAdUnitId,
      size: size,
      request: _adRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) => onAdLoaded?.call(),
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          debugPrint('BannerAd failed to load: $error');
        },
      ),
    )..load();
  }

  void loadRewardedAd() async {
    if (kIsWeb) return;

    // Ensure SDK is initializing or wait for it
    if (!_sdkReady) {
      debugPrint('AdManager: Waiting for SDK to initialize before loading rewarded ad...');
      if (_initFuture == null) {
        init();
      }
      await _initFuture;
      if (!_sdkReady) {
         debugPrint('AdManager: SDK still not ready after waiting.');
         return;
      }
    }

    if (_isLoading || _rewardedAd != null) {
      _adStatusController.add(isLoaded);
      return;
    }

    _isLoading = true;
    _adStatusController.add(false);

    debugPrint("AdManager: Loading Rewarded Ad... Attempt: ${_loadAttempts + 1}");

    RewardedAd.load(
      adUnitId: _rewardedAdUnitId,
      request: _adRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint("AdManager: Rewarded Ad loaded successfully");
          _rewardedAd = ad;
          _isLoading = false;
          _loadAttempts = 0;
          _adStatusController.add(true);

          _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              debugPrint("AdManager: Ad dismissed");
              ad.dispose();
              _rewardedAd = null;
              _isFullscreenAdShowing = false;
              _adStatusController.add(false);
              loadRewardedAd();
            },
            onAdFailedToShowFullScreenContent: (ad, error) {
              debugPrint("AdManager: Ad failed to show: ${error.message}");
              ad.dispose();
              _rewardedAd = null;
              _isFullscreenAdShowing = false;
              _adStatusController.add(false);
              loadRewardedAd();
            },
          );
        },
        onAdFailedToLoad: (error) {
          debugPrint("AdManager: Rewarded Ad failed to load: ${error.message}");
          _isLoading = false;
          _rewardedAd = null;
          _loadAttempts++;
          _adStatusController.add(false);

          // Retry with capped backoff, stop auto-retrying after too many
          // consecutive failures to avoid background overload. Explicit
          // calls to loadRewardedAd()/showRewardedAd() still retry.
          if (_loadAttempts >= 10) {
            debugPrint(
                "AdManager: Too many failed attempts, pausing auto-retry");
            return;
          }
          int retrySeconds = (_loadAttempts * 10).clamp(5, 60);
          Future.delayed(
              Duration(seconds: retrySeconds), () => loadRewardedAd());
        },
      ),
    );
  }

  Future<void> showRewardedAd(
      {required Function(RewardItem?) onUserEarnedReward,
      VoidCallback? onAdFailed,
      String? ssvUserId,
      String? ssvCustomData}) async {
    final ad = _rewardedAd;
    if (ad != null && !_isFullscreenAdShowing) {
      if ((ssvUserId == null) != (ssvCustomData == null)) {
        onAdFailed?.call();
        return;
      }
      if (ssvUserId != null && ssvCustomData != null) {
        try {
          await ad.setServerSideOptions(ServerSideVerificationOptions(
            userId: ssvUserId,
            customData: ssvCustomData,
          ));
        } catch (error) {
          debugPrint('AdManager: Failed to set rewarded SSV data: $error');
          onAdFailed?.call();
          return;
        }
      }
      _rewardedAd = null;
      _isFullscreenAdShowing = true;
      ad.show(onUserEarnedReward: (ad, reward) {
        onUserEarnedReward(reward);
      });
    } else {
      debugPrint("AdManager: No ad available to show");
      onAdFailed?.call();
      loadRewardedAd();
    }
  }
}
