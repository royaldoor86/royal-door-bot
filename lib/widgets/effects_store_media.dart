import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lottie/lottie.dart';
import 'package:video_player/video_player.dart';

import '../services/effects/effects_manifest.dart';
import '../services/effects/effects_player.dart';
import 'app_network_image.dart';

/// يعرض وسائط المتجر/المؤثرات عبر EffectsCoordinator:
/// كاش محلي + manifest + fallback للروابط القديمة.
class EffectsStoreMedia extends StatefulWidget {
  const EffectsStoreMedia({
    super.key,
    this.effectId,
    this.effectVersion,
    this.kind = 'generic',
    this.fallbackImageUrl = '',
    this.fallbackVideoUrl,
    this.lottieUrl,
    this.mediaType = '',
    this.fit = BoxFit.contain,
    this.width,
    this.height,
    this.animate = true,
    this.waitForDownload = true,
    this.preferLowData = false,
    this.placeholder,
    this.errorWidget,
  });

  final String? effectId;
  final int? effectVersion;
  final String kind;
  final String fallbackImageUrl;
  final String? fallbackVideoUrl;
  final String? lottieUrl;
  final String mediaType;
  final BoxFit fit;
  final double? width;
  final double? height;
  final bool animate;
  final bool waitForDownload;
  final bool preferLowData;
  final Widget? placeholder;
  final Widget? errorWidget;

  @override
  State<EffectsStoreMedia> createState() => _EffectsStoreMediaState();
}

class _EffectsStoreMediaState extends State<EffectsStoreMedia> {
  Future<PreparedEffect>? _future;
  String _signature = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant EffectsStoreMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_signatureFor(widget) != _signature) {
      _start();
    }
  }

  String _signatureFor(EffectsStoreMedia w) => [
        w.effectId,
        w.effectVersion,
        w.kind,
        w.fallbackImageUrl,
        w.fallbackVideoUrl,
        w.lottieUrl,
        w.mediaType,
        w.waitForDownload,
        w.preferLowData,
      ].join('|');

  void _start() {
    _signature = _signatureFor(widget);
    _future = EffectsPlayer.prepare(
      _request(),
      waitForDownload: widget.waitForDownload,
      timeout: const Duration(seconds: 8),
      forPreload: false,
    );
  }

  EffectRequest _request() {
    final lottie = widget.lottieUrl?.trim() ?? '';
    final image = widget.fallbackImageUrl.trim();
    return EffectRequest(
      effectId: widget.effectId,
      effectVersion: widget.effectVersion,
      kind: widget.kind,
      fallbackImageUrl: lottie.isNotEmpty ? lottie : image,
      fallbackVideoUrl: widget.fallbackVideoUrl ?? '',
      raw: {
        'mediaType': widget.mediaType,
        'lottieUrl': lottie,
        'preferLowData': widget.preferLowData,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PreparedEffect>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return widget.placeholder ?? const SizedBox.shrink();
        }
        final prepared = snap.data;
        if (prepared == null) {
          return widget.errorWidget ?? _defaultError();
        }
        return _buildMedia(prepared);
      },
    );
  }

  Widget _defaultError() =>
      widget.errorWidget ?? const Icon(Icons.broken_image, color: Colors.white24);

  Widget _buildMedia(PreparedEffect prepared) {
    final local = prepared.hasLocal ? prepared.localPath! : null;
    final remote = prepared.remoteUrl.isNotEmpty
        ? prepared.remoteUrl
        : (widget.fallbackVideoUrl?.isNotEmpty == true
            ? widget.fallbackVideoUrl!
            : (widget.lottieUrl?.isNotEmpty == true
                ? widget.lottieUrl!
                : widget.fallbackImageUrl));

    if (prepared.playbackKind == 'video') {
      if (local == null && remote.isEmpty) return _defaultError();
      return _EffectsVideoPreview(effect: prepared, fit: widget.fit);
    }

    if (prepared.playbackKind == 'lottie' || _looksLikeLottie(remote, local)) {
      if (local != null) {
        return Lottie.file(
          File(local),
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          animate: widget.animate,
          repeat: true,
        );
      }
      if (remote.isEmpty) return _defaultError();
      return Lottie.network(
        remote,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        animate: widget.animate,
        repeat: true,
        errorBuilder: (context, error, stackTrace) => _defaultError(),
      );
    }

    if (local != null) {
      if (_looksLikeSvg(local)) {
        return SvgPicture.memory(
          File(local).readAsBytesSync(),
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
        );
      }
      return Image.file(
        File(local),
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        errorBuilder: (context, error, stackTrace) => _defaultError(),
      );
    }

    if (remote.isEmpty) return _defaultError();
    if (_looksLikeSvg(remote)) {
      return SvgPicture.network(
        remote,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
      );
    }
    return SmartCachedImage(
      imageUrl: remote,
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
      placeholder: (context, url) => widget.placeholder ?? const SizedBox.shrink(),
      errorWidget: (context, url, error) => _defaultError(),
    );
  }

  bool _looksLikeLottie(String? remote, String? local) {
    final path = (local ?? remote ?? '').toLowerCase().split('?').first;
    return path.endsWith('.json') || path.contains('lottie');
  }

  bool _looksLikeSvg(String path) =>
      path.toLowerCase().split('?').first.endsWith('.svg');
}

class _EffectsVideoPreview extends StatefulWidget {
  const _EffectsVideoPreview({required this.effect, required this.fit});

  final PreparedEffect effect;
  final BoxFit fit;

  @override
  State<_EffectsVideoPreview> createState() => _EffectsVideoPreviewState();
}

class _EffectsVideoPreviewState extends State<_EffectsVideoPreview> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant _EffectsVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effect.localPath != widget.effect.localPath ||
        oldWidget.effect.remoteUrl != widget.effect.remoteUrl) {
      _disposeController();
      _init();
    }
  }

  Future<void> _init() async {
    try {
      final controller = EffectsPlayer.createVideoController(widget.effect);
      _controller = controller;
      await controller.initialize();
      if (!mounted) return;
      controller
        ..setLooping(true)
        ..setVolume(0)
        ..play();
      setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _disposeController() {
    _controller?.dispose();
    _controller = null;
    _ready = false;
    _failed = false;
  }

  @override
  void dispose() {
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Icon(Icons.broken_image, color: Colors.white24);
    }
    final controller = _controller;
    if (!_ready || controller == null || !controller.value.isInitialized) {
      return const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final size = controller.value.size;
    final w = size.width > 0 ? size.width : 16.0;
    final h = size.height > 0 ? size.height : 16.0;
    return SizedBox.expand(
      child: FittedBox(
        fit: widget.fit == BoxFit.cover ? BoxFit.cover : BoxFit.contain,
        child: SizedBox(
          width: w,
          height: h,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}
