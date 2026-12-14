import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_manager.dart';
import 'web_native_ad.dart';

class RoyalNativeAdCard extends StatefulWidget {
  final EdgeInsets? margin;
  final bool isSponsored;

  const RoyalNativeAdCard({
    super.key,
    this.margin,
    this.isSponsored = false,
  });

  @override
  State<RoyalNativeAdCard> createState() => _RoyalNativeAdCardState();
}

class _RoyalNativeAdCardState extends State<RoyalNativeAdCard>
    with AutomaticKeepAliveClientMixin {
  NativeAd? _nativeAd;
  bool _isAdLoaded = false;
  bool _adFailed = false;
  int _retryCount = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _loadAd();
    }
  }

  void _loadAd() {
    if (_retryCount >= 3) {
      setState(() => _adFailed = true);
      return;
    }

    _nativeAd = AdManager().getNativeAd(
      onAdLoaded: () {
        if (mounted) {
          setState(() {
            _isAdLoaded = true;
            _adFailed = false;
            _retryCount = 0;
          });
        }
      },
      onAdFailed: (error) {
        debugPrint('RoyalNativeAdCard: Ad failed to load: $error');
        if (mounted) {
          _retryCount++;
          if (_retryCount < 3) {
            // Retry after delay
            Future.delayed(Duration(seconds: _retryCount * 5), () {
              if (mounted) _loadAd();
            });
          } else {
            setState(() {
              _isAdLoaded = false;
              _adFailed = true;
            });
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _nativeAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (kIsWeb) {
      return Container(
        margin: widget.margin ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: const WebNativeAd(),
      );
    }

    if (_adFailed) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: widget.margin ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: widget.isSponsored
          ? BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF1A237E).withValues(alpha: 0.3),
                  const Color(0xFF0A192F).withValues(alpha: 0.3),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFD4AF37).withValues(alpha: 0.3),
                width: 1,
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isSponsored) _buildSponsoredHeader(),
          SizedBox(
            height: 300,
            child: _isAdLoaded && _nativeAd != null ? AdWidget(ad: _nativeAd!) : _buildPlaceholder(),
          ),
        ],
      ),
    );
  }

  Widget _buildSponsoredHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFD4AF37).withValues(alpha: 0.2),
            const Color(0xFF7C4DFF).withValues(alpha: 0.1),
          ],
        ),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: const Row(
        children: [
          Icon(Icons.star, color: Color(0xFFD4AF37), size: 16),
          SizedBox(width: 8),
          Text(
            'منشور ممول',
            style: TextStyle(
              color: Color(0xFFD4AF37),
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          Spacer(),
          Text(
            'إعلان',
            style: TextStyle(
              color: Colors.white38,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      width: double.infinity,
      height: 300,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFD4AF37)),
          ),
        ),
      ),
    );
  }
}
