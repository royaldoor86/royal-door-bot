import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'dart:async';
import 'dart:ui';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:royaldoor/widgets/app_network_image.dart';
import 'package:royaldoor/services/effects/effects_manifest.dart';
import 'package:royaldoor/services/effects/effects_player.dart';
import 'package:royaldoor/services/storage_service.dart';
import 'dart:io';

class RoyalGiftAnimation extends StatefulWidget {
  final String giftName;
  final String giftImageUrl;
  final String? giftVideoUrl;
  final String senderName;
  final String receiverName;
  final int count;
  final String? giftType;
  final String? soundUrl;
  final VoidCallback onComplete;
  final String? effectId;
  final int? effectVersion;
  final String? eventId;
  final DateTime? playAt;
  final Map<String, dynamic>? effectRaw;

  const RoyalGiftAnimation({
    super.key,
    required this.giftName,
    required this.giftImageUrl,
    this.giftVideoUrl,
    required this.senderName,
    required this.receiverName,
    required this.count,
    this.giftType,
    this.soundUrl,
    required this.onComplete,
    this.effectId,
    this.effectVersion,
    this.eventId,
    this.playAt,
    this.effectRaw,
  });

  @override
  State<RoyalGiftAnimation> createState() => _RoyalGiftAnimationState();
}

class _RoyalGiftAnimationState extends State<RoyalGiftAnimation>
    with TickerProviderStateMixin {
  late AnimationController _mainController;
  late Animation<double> _opacityAnimation;
  VideoPlayerController? _videoController;
  final AudioPlayer _audioPlayer = AudioPlayer();
  Timer? _displayTimer;
  Timer? _failsafeTimer;
  bool _isClosing = false;
  bool _timerStarted = false;
  bool _videoFailed = false;
  PreparedEffect? _prepared;

  EffectRequest get _request => EffectRequest(
        effectId: widget.effectId,
        effectVersion: widget.effectVersion,
        kind: 'gift',
        fallbackImageUrl: widget.giftImageUrl,
        fallbackVideoUrl: widget.giftVideoUrl ?? '',
        eventId: widget.eventId,
        playAt: widget.playAt,
        soundUrl: widget.soundUrl,
        raw: {
          ...?widget.effectRaw,
          'giftType': widget.giftType,
          'preferLowData': widget.effectRaw?['preferLowData'] == true,
        },
      );

  String get _effectiveMediaUrl {
    final prepared = _prepared;
    if (prepared != null && prepared.remoteUrl.isNotEmpty) {
      return prepared.remoteUrl;
    }
    if (widget.giftVideoUrl != null && widget.giftVideoUrl!.isNotEmpty) {
      return widget.giftVideoUrl!;
    }
    if (widget.giftImageUrl.isNotEmpty) {
      return widget.giftImageUrl;
    }
    return widget.giftVideoUrl ?? '';
  }

  String _cleanUrl(String url) =>
      url.split('?').first.split('#').first.toLowerCase();

  bool _isVideo(String url) {
    final u = _cleanUrl(url);
    return u.endsWith('.mp4') || u.endsWith('.mov') || u.endsWith('.webm');
  }

  bool get _isGiftVideo {
    final prepared = _prepared;
    if (prepared != null) {
      return !_videoFailed &&
          (prepared.isVideo ||
              widget.giftType == 'video' ||
              (widget.giftVideoUrl?.isNotEmpty ?? false) ||
              _isVideo(_effectiveMediaUrl));
    }
    return !_videoFailed &&
        (widget.giftType == 'video' ||
            (widget.giftVideoUrl?.isNotEmpty ?? false) ||
            _isVideo(_effectiveMediaUrl));
  }

  bool _isGif(String url) {
    return _cleanUrl(url).endsWith('.gif');
  }

  @override
  void initState() {
    super.initState();

    _mainController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(parent: _mainController, curve: Curves.easeIn));

    _mainController.forward();
    // مؤقت أمان: يضمن إنهاء أي هدية مهما كان نوعها أو حالة تحميلها
    _failsafeTimer = Timer(const Duration(seconds: 30), _finishAnimation);
    _prepareMedia();
  }

  Future<void> _prepareMedia() async {
    final request = _request;
    PreparedEffect prepared;
    try {
      prepared = await EffectsPlayer.prepare(request,
          waitForDownload: true, timeout: const Duration(seconds: 8));
    } catch (_) {
      prepared = PreparedEffect(
        request: request,
        remoteUrl: _effectiveMediaUrl,
        playbackKind: _legacyKindFallback(),
      );
    }
    if (!mounted) return;

    final isVideo = EffectsPlayer.isVideo(prepared) || _isGiftVideoFor(prepared);
    setState(() {
      _prepared = prepared;
    });

    if (isVideo) {
      await _initVideo(prepared);
    } else {
      _playGiftSound();
      // Lottie والصور المحلية لا تنتظر imageBuilder — نبدأ عدّاد العرض فوراً
      if (prepared.playbackKind == 'lottie' || prepared.hasLocal) {
        _startDisplayTimer(const Duration(seconds: 8));
      }
    }
  }

  String _legacyKindFallback() {
    final u = _cleanUrl(_effectiveMediaUrl);
    if (u.endsWith('.mp4') || u.endsWith('.mov') || u.endsWith('.webm')) {
      return 'video';
    }
    if (u.endsWith('.gif') || u.endsWith('.webp')) return 'animatedImage';
    return 'image';
  }

  bool _isGiftVideoFor(PreparedEffect prepared) {
    if (prepared.playbackKind == 'video') return true;
    if (widget.giftType == 'video') return true;
    if (widget.giftVideoUrl?.isNotEmpty ?? false) return true;
    return _isVideo(_effectiveMediaUrl);
  }

  Future<void> _initVideo(PreparedEffect prepared) async {
    final mediaUrl = prepared.hasLocal ? '' : prepared.remoteUrl;
    final resolvedUrl = mediaUrl.isNotEmpty
        ? await StorageService.resolveMediaUrl(mediaUrl)
        : '';
    if (!mounted) return;
    try {
      _videoController = prepared.hasLocal
          ? VideoPlayerController.file(File(prepared.localPath!))
          : VideoPlayerController.networkUrl(Uri.parse(resolvedUrl.isNotEmpty ? resolvedUrl : mediaUrl));
      await _videoController!.initialize();
      if (!mounted) return;
      setState(() {});
      _videoController?.setVolume(1.0);
      _videoController?.setLooping(true);
      _videoController?.addListener(_onVideoProgress);
      _videoController?.play();
      // الفيديو يُعرض حتى نهايته أو 20 ثانية كحد أقصى — أيهما أولاً
      _startDisplayTimer(const Duration(seconds: 20));
    } catch (error) {
      debugPrint("Video initialization error: $error");
      if (mounted) {
        setState(() => _videoFailed = true);
        _startDisplayTimer(const Duration(seconds: 12));
      }
    }
  }

  void _onVideoProgress() {
    final controller = _videoController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isClosing) {
      return;
    }
    // عند انتهاء الفيديو نكمل العرض مؤقتاً ثم ننهي — لا نعيد التشغيل من البداية
    if (controller.value.position >= controller.value.duration &&
        controller.value.duration > Duration.zero) {
      _finishAnimation();
    }
  }

  void _finishAnimation() {
    if (_isClosing) return;
    _isClosing = true;
    _displayTimer?.cancel();
    _failsafeTimer?.cancel();
    if (mounted) {
      _mainController.reverse().then((_) => widget.onComplete());
    }
  }

  void _startDisplayTimer(Duration duration) {
    _displayTimer?.cancel();
    _displayTimer = Timer(duration, () {
      if (mounted) {
        _finishAnimation();
      }
    });
  }

  Future<void> _playGiftSound() async {
    try {
      if (widget.soundUrl != null && widget.soundUrl!.isNotEmpty) {
        await _audioPlayer.play(UrlSource(widget.soundUrl!));
      }
    } catch (e) {
      debugPrint("Sound Error: $e");
    }
  }

  @override
  void dispose() {
    _displayTimer?.cancel();
    _failsafeTimer?.cancel();
    _mainController.dispose();
    _videoController?.removeListener(_onVideoProgress);
    _videoController?.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // خلفية داكنة مع تأثير ضبابي
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
              child: Container(
                color: Colors.black.withValues(alpha: 0.85),
              ),
            ),
          ),
          // تأثيرات إضاءة خلفية
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.0,
                    colors: [
                      Colors.amber.withValues(alpha: 0.1),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // المحتوى الرئيسي
          Center(
            child: AnimatedBuilder(
              animation: _mainController,
              builder: (context, child) {
                final prepared = _prepared;
                final isVideo = _isGiftVideo;
                final mediaUrl = _effectiveMediaUrl;
                final isLocal = prepared?.hasLocal == true &&
                    !isVideo &&
                    prepared!.playbackKind != 'lottie';
                final isLottie = !isVideo &&
                    (prepared?.playbackKind == 'lottie' ||
                        _cleanUrl(mediaUrl).endsWith('.json'));
                final Widget mediaChild;
                if (isVideo) {
                  mediaChild = (_videoController != null &&
                          _videoController!.value.isInitialized
                      ? SizedBox.expand(
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox(
                              width: _videoController!.value.size.width,
                              height: _videoController!.value.size.height,
                              child: VideoPlayer(_videoController!),
                            ),
                          ),
                        )
                      : const Center(
                          child: CircularProgressIndicator(
                              color: Colors.amber)));
                } else if (isLottie) {
                  final lottieLocal =
                      prepared?.hasLocal == true ? prepared!.localPath : null;
                  mediaChild = lottieLocal != null
                      ? Lottie.file(
                          File(lottieLocal),
                          width: MediaQuery.of(context).size.width * 0.95,
                          height: MediaQuery.of(context).size.height * 0.75,
                          fit: BoxFit.contain,
                          repeat: true,
                        )
                      : Lottie.network(
                          mediaUrl,
                          width: MediaQuery.of(context).size.width * 0.95,
                          height: MediaQuery.of(context).size.height * 0.75,
                          fit: BoxFit.contain,
                          repeat: true,
                          errorBuilder: (_, __, ___) => const SizedBox(),
                        );
                } else {
                  mediaChild = isLocal
                      ? Image.file(
                          File(prepared.localPath!),
                          width: MediaQuery.of(context).size.width * 0.95,
                          height: MediaQuery.of(context).size.height * 0.75,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(),
                        )
                      : SmartCachedImage(
                            imageUrl: mediaUrl,
                            width: MediaQuery.of(context).size.width * 0.95,
                            height: MediaQuery.of(context).size.height * 0.75,
                            fit: BoxFit.contain,
                            placeholder: (context, url) => const Center(
                              child: CircularProgressIndicator(
                                  color: Colors.pinkAccent),
                            ),
                            errorWidget: (context, url, error) =>
                                const SizedBox(),
                            fadeInDuration: const Duration(milliseconds: 500),
                            fadeOutDuration: const Duration(milliseconds: 500),
                            memCacheWidth: 1200,
                            memCacheHeight: 1200,
                            imageBuilder: (context, imageProvider) {
                              // نبدأ التايمر الحقيقي بعد تحميل الصورة
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!_isClosing && !_timerStarted) {
                                  _timerStarted = true;
                                  final isGif = widget.giftType == 'gif' ||
                                      _isGif(mediaUrl);
                                  _startDisplayTimer(isGif
                                      ? const Duration(seconds: 15)
                                      : const Duration(seconds: 8));
                                }
                              });
                              return Image(
                                image: imageProvider,
                                width: MediaQuery.of(context).size.width * 0.95,
                                height:
                                    MediaQuery.of(context).size.height * 0.75,
                                fit: BoxFit.contain,
                              );
                            },
                          );
                }
                return Opacity(
                  opacity: _opacityAnimation.value,
                  child: Center(child: mediaChild),
                );
              },
            ),
          ),
          // معلومات الهدية بتصميم ناعم وعصري
          Positioned(
            bottom: 50,
            left: 20,
            right: 20,
            child: FadeTransition(
              opacity: _opacityAnimation,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // تفاصيل الهدية (جهة اليسار)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "${widget.senderName} أهدى ${widget.receiverName}",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 16,
                            fontWeight: FontWeight.w300,
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                blurRadius: 4,
                              )
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [Colors.amber, Colors.orangeAccent],
                          ).createShader(bounds),
                          child: Text(
                            "${widget.giftName} x${widget.count}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // زر التخطي (جهة اليمين)
                  GestureDetector(
                    onTap: _finishAnimation,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.2),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                          )
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'تخطي',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.white.withValues(alpha: 0.8),
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
