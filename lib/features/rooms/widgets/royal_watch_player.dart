import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../../models/royal_watch_model.dart';
import '../../../services/royal_watch_service.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/app_network_image.dart';

class RoyalWatchSurface extends StatefulWidget {
  final RoyalWatchService service;
  final bool expanded;
  final BoxConstraints constraints;
  final VoidCallback onMinimize;
  final VoidCallback onClose;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;

  const RoyalWatchSurface({
    super.key,
    required this.service,
    required this.expanded,
    required this.constraints,
    required this.onMinimize,
    required this.onClose,
    this.onDragUpdate,
    this.onDragEnd,
  });

  @override
  State<RoyalWatchSurface> createState() => _RoyalWatchSurfaceState();
}

class _RoyalWatchSurfaceState extends State<RoyalWatchSurface> {
  final TextEditingController _urlController = TextEditingController();
  RoyalWatchVideoInfo? _preview;
  bool _isLoadingPreview = false;
  bool _isStarting = false;
  String? _formError;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.service,
      builder: (context, _) {
        final service = widget.service;
        if (!service.hasActiveWatch) {
          return widget.expanded
              ? _buildEmptyState(service)
              : const SizedBox.shrink();
        }
        return _buildSurface(service);
      },
    );
  }

  // Keep a single widget tree shape for both expanded and mini modes.
  // The video slot is keyed so Flutter reuses the same YoutubePlayer element —
  // recreating it would reload the iframe and restart playback.
  Widget _buildSurface(RoyalWatchService service) {
    final expanded = widget.expanded;
    return GestureDetector(
      onPanUpdate: expanded
          ? null
          : (details) => widget.onDragUpdate?.call(details.delta),
      onPanEnd: expanded ? null : (_) => widget.onDragEnd?.call(),
      behavior: HitTestBehavior.translucent,
      child: Container(
        decoration: expanded
            ? const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF1B0F3B),
                    Color(0xFF120A24),
                    Color(0xFF07030F)
                  ],
                ),
              )
            : BoxDecoration(
                color: const Color(0xF20B0718),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFFC026D3).withValues(alpha: 0.55),
                  width: 1.2,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66C026D3),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                  BoxShadow(color: Colors.black54, blurRadius: 14),
                ],
              ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (expanded) _buildHeader(service),
            Expanded(
              key: const ValueKey('royal_watch_video_slot'),
              child: _buildVideoArea(service, expanded: expanded),
            ),
            if (expanded)
              _buildExpandedControls(service)
            else
              _buildMiniBar(service),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoArea(RoyalWatchService service, {required bool expanded}) {
    final controller = service.playerController;
    if (controller == null) {
      return _buildPlayerPlaceholder(service);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : widget.constraints.maxWidth;
        final height =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
                ? constraints.maxHeight
                : width * 9 / 16;
        return ClipRRect(
          borderRadius: expanded
              ? BorderRadius.zero
              : const BorderRadius.vertical(top: Radius.circular(16)),
          child: YoutubePlayer(
            controller: controller,
            aspectRatio: width > 0 && height > 0 ? width / height : 16 / 9,
            autoFullScreen: false,
            enableFullScreenOnVerticalDrag: false,
            keepAlive: true,
            controlsBuilder: (context, isFullscreen) => expanded
                ? _buildExpandedVideoOverlay(service, controller)
                : _buildMiniVideoOverlay(service, controller),
          ),
        );
      },
    );
  }

  Widget _buildPlayerPlaceholder(RoyalWatchService service) {
    final state = service.state;
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (state?.thumbnailUrl.isNotEmpty == true)
            SmartNetworkImage(
              state!.thumbnailUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          Container(color: Colors.black.withValues(alpha: 0.45)),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 42,
                  height: 42,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: Color(0xFFE879F9),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  state?.title ?? 'Royal Watch',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'جاري مزامنة الفيديو لجميع أعضاء الغرفة...',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(RoyalWatchService service) {
    final state = service.state;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFEC4899).withValues(alpha: 0.35),
                  blurRadius: 14,
                ),
              ],
            ),
            child:
                const Icon(Icons.ondemand_video, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Royal Watch 👑',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  state?.title ?? 'لا يوجد فيديو نشط',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                Text(
                  'بواسطة ${state?.addedByName ?? 'المالك'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(color: Color(0xFFE879F9), fontSize: 11),
                ),
              ],
            ),
          ),
          _buildViewerCount(service.roomId),
          if (service.canManageWatch)
            IconButton(
              tooltip: 'صلاحيات التحكم',
              onPressed: _showControllerSheet,
              icon: const Icon(Icons.admin_panel_settings,
                  color: Color(0xFFE879F9)),
            ),
          if (service.canManageWatch)
            IconButton(
              tooltip: 'تغيير الفيديو',
              onPressed: _promptNewVideo,
              icon: const Icon(Icons.video_library, color: Color(0xFF67E8F9)),
            ),
          IconButton(
            tooltip: 'تصغير',
            onPressed: widget.onMinimize,
            icon: const Icon(Icons.picture_in_picture_alt, color: Colors.white),
          ),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: widget.onClose,
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildViewerCount(String roomId) {
    return StableStreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('rooms')
          .doc(roomId)
          .collection('online_users')
          .snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.hasData ? snapshot.data!.docs.length : 0;
        return Container(
          margin: const EdgeInsets.only(left: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white24),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.visibility, color: Colors.white70, size: 14),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildExpandedControls(RoyalWatchService service) {
    final controller = service.playerController;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
      ),
      child: controller == null
          ? const SizedBox(height: 18)
          : _buildControlButtons(service, controller, compact: false),
    );
  }

  Widget _buildMiniBar(RoyalWatchService service) {
    final state = service.state;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF7C3AED), Color(0xFFDB2777)],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: service.canControlWatch ? service.togglePlayPause : null,
            icon: Icon(
              service.isPlaying ? Icons.pause : Icons.play_arrow,
              color: Colors.white,
              size: 18,
            ),
          ),
          Expanded(
            child: Text(
              state?.title ?? 'Royal Watch',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: widget.onMinimize,
            icon: const Icon(Icons.open_in_full, color: Colors.white, size: 17),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: widget.onClose,
            icon: const Icon(Icons.close, color: Colors.white, size: 17),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButtons(
    RoyalWatchService service,
    YoutubePlayerController controller, {
    required bool compact,
  }) {
    final canControl = service.canControlWatch;
    return YoutubeValueBuilder(
      controller: controller,
      builder: (context, value) {
        return StableStreamBuilder<YoutubeVideoState>(
          stream: controller.videoStateStream,
          builder: (context, snapshot) {
            final position = snapshot.data?.position ?? Duration.zero;
            final duration = value.metaData.duration;
            final fraction = duration.inMilliseconds > 0
                ? (position.inMilliseconds / duration.inMilliseconds)
                    .clamp(0.0, 1.0)
                : 0.0;

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _controlIcon(
                      icon: Icons.replay_10,
                      tooltip: 'تأخير 10 ثوانٍ',
                      enabled: canControl,
                      onTap: () => service.seekBy(-10),
                    ),
                    const SizedBox(width: 8),
                    _controlIcon(
                      icon: value.playerState == PlayerState.playing
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      tooltip: value.playerState == PlayerState.playing
                          ? 'إيقاف مؤقت'
                          : 'تشغيل',
                      enabled: canControl,
                      size: compact ? 42 : 54,
                      onTap: service.togglePlayPause,
                    ),
                    const SizedBox(width: 8),
                    _controlIcon(
                      icon: Icons.stop_circle_outlined,
                      tooltip: 'إيقاف',
                      enabled: canControl,
                      onTap: service.stopVideo,
                    ),
                    const SizedBox(width: 8),
                    _controlIcon(
                      icon: Icons.forward_10,
                      tooltip: 'تقديم 10 ثوانٍ',
                      enabled: canControl,
                      onTap: () => service.seekBy(10),
                    ),
                    if (!canControl) ...[
                      const SizedBox(width: 10),
                      const Icon(Icons.lock_outline,
                          color: Colors.white54, size: 18),
                      const SizedBox(width: 4),
                      const Text(
                        'مشاهدة فقط',
                        style: TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      _formatDuration(position),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, barConstraints) {
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: canControl &&
                                    duration.inMilliseconds > 0 &&
                                    barConstraints.maxWidth > 0
                                ? (details) {
                                    final fraction = (details.localPosition.dx /
                                            barConstraints.maxWidth)
                                        .clamp(0.0, 1.0);
                                    service.seekTo(
                                        (fraction * duration.inMilliseconds)
                                            .round());
                                  }
                                : null,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: fraction,
                                minHeight: 6,
                                backgroundColor: Colors.white24,
                                valueColor: const AlwaysStoppedAnimation(
                                  Color(0xFFE879F9),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatDuration(duration),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
                if (service.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      service.error!,
                      style: const TextStyle(
                          color: Colors.redAccent, fontSize: 11),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _controlIcon({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onTap,
    double size = 38,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: enabled ? onTap : null,
        child: Container(
          width: size + 8,
          height: size + 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.05),
            border: Border.all(
              color: enabled
                  ? const Color(0xFFE879F9).withValues(alpha: 0.6)
                  : Colors.white12,
            ),
          ),
          child: Icon(
            icon,
            color: enabled ? Colors.white : Colors.white38,
            size: size,
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedVideoOverlay(
    RoyalWatchService service,
    YoutubePlayerController controller,
  ) {
    return YoutubeValueBuilder(
      controller: controller,
      buildWhen: (oldValue, newValue) =>
          oldValue.playerState != newValue.playerState,
      builder: (context, value) {
        final showCenterPlay = value.playerState == PlayerState.paused ||
            value.playerState == PlayerState.ended ||
            value.playerState == PlayerState.cued;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (showCenterPlay)
              Center(
                child: GestureDetector(
                  onTap:
                      service.canControlWatch ? service.togglePlayPause : null,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withValues(alpha: 0.45),
                      border: Border.all(
                        color: const Color(0xFFE879F9).withValues(alpha: 0.8),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.play_arrow,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                ),
              ),
            if (value.playerState == PlayerState.buffering)
              const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFFE879F9),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildMiniVideoOverlay(
    RoyalWatchService service,
    YoutubePlayerController controller,
  ) {
    return YoutubeValueBuilder(
      controller: controller,
      buildWhen: (oldValue, newValue) =>
          oldValue.playerState != newValue.playerState,
      builder: (context, value) {
        if (value.playerState != PlayerState.paused &&
            value.playerState != PlayerState.ended &&
            value.playerState != PlayerState.cued) {
          return const SizedBox.shrink();
        }
        return Center(
          child: GestureDetector(
            onTap: service.canControlWatch ? service.togglePlayPause : null,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.55),
                border: Border.all(color: const Color(0xFFE879F9), width: 1),
              ),
              child:
                  const Icon(Icons.play_arrow, color: Colors.white, size: 24),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(RoyalWatchService service) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B0F3B), Color(0xFF120A24), Color(0xFF07030F)],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 520),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: const Color(0xFFC026D3).withValues(alpha: 0.45),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                    blurRadius: 30,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFFEC4899).withValues(alpha: 0.45),
                          blurRadius: 24,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.ondemand_video,
                        color: Colors.white, size: 42),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Royal Watch 👑',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'شاهدوا فيديو YouTube معاً داخل الغرفة مع استمرار الصوت والمحادثة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  if (!service.canManageWatch)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock_outline,
                              color: Color(0xFFE879F9), size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'يمكنك مشاهدة الفيديو فقط. أضف رابطاً عندما يبدأ المالك أو مشرف Royal Watch.',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    TextField(
                      controller: _urlController,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'https://www.youtube.com/watch?v=...',
                        hintStyle: const TextStyle(color: Colors.white38),
                        filled: true,
                        fillColor: Colors.black.withValues(alpha: 0.35),
                        prefixIcon:
                            const Icon(Icons.link, color: Color(0xFFE879F9)),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (_formError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _formError!,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isLoadingPreview ? null : _previewVideo,
                            icon: _isLoadingPreview
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.info_outline),
                            label: const Text('معاينة'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFFE879F9)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _canStart ? _startWatch : null,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('بدء'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF7C3AED),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_preview != null) _buildPreviewCard(_preview!),
                  ],
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: widget.onMinimize,
                    icon: const Icon(Icons.picture_in_picture_alt,
                        color: Colors.white70),
                    label: const Text('عودة إلى الغرفة'),
                    style:
                        TextButton.styleFrom(foregroundColor: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool get _canStart =>
      !_isStarting && _preview != null && _urlController.text.trim().isNotEmpty;

  Future<void> _previewVideo() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() => _formError = 'أدخل رابط فيديو YouTube أولاً');
      return;
    }
    setState(() {
      _isLoadingPreview = true;
      _formError = null;
    });
    try {
      final info = await widget.service.fetchVideoInfo(url);
      if (!mounted) return;
      setState(() => _preview = info);
    } catch (e) {
      if (!mounted) return;
      setState(() => _formError = 'الرابط غير صالح أو الفيديو غير متاح');
    } finally {
      if (mounted) setState(() => _isLoadingPreview = false);
    }
  }

  Future<void> _startWatch() async {
    final url = _preview?.videoUrl ?? _urlController.text.trim();
    setState(() {
      _isStarting = true;
      _formError = null;
    });
    try {
      await widget.service.startWatch(url);
      _urlController.clear();
      _preview = null;
    } catch (e) {
      if (mounted) {
        setState(() => _formError = 'تعذر بدء المشاهدة، حاول مرة أخرى');
      }
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Widget _buildPreviewCard(RoyalWatchVideoInfo info) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SmartNetworkImage(
              info.thumbnailUrl,
              width: 110,
              height: 64,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 110,
                height: 64,
                color: Colors.white10,
                child: const Icon(Icons.videocam_off, color: Colors.white38),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  info.channelTitle.isEmpty ? 'YouTube' : info.channelTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _promptNewVideo() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF17102E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'تغيير فيديو Royal Watch',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: controller,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: 'https://www.youtube.com/watch?v=...',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: Colors.black.withValues(alpha: 0.35),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
            ),
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('بدء'),
          ),
        ],
      ),
    );

    if (result == null || result.isEmpty || !mounted) return;
    try {
      await widget.service.startWatch(result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر بدء الفيديو، تحقق من الرابط')),
        );
      }
    }
  }

  void _showControllerSheet() {
    final service = widget.service;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Container(
        height: MediaQuery.of(sheetContext).size.height * 0.65,
        decoration: const BoxDecoration(
          color: Color(0xFF120A24),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'من يمكنه التحكم في Royal Watch؟',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              child: StableStreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('rooms')
                    .doc(service.roomId)
                    .collection('online_users')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snapshot.data!.docs;
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('لا يوجد أعضاء متصلون حالياً',
                          style: TextStyle(color: Colors.white54)),
                    );
                  }
                  return ListView.separated(
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(
                      color: Colors.white10,
                      height: 1,
                    ),
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      final uid = data['uid']?.toString() ?? docs[index].id;
                      final name = data['name']?.toString() ?? 'عضو';
                      final photo = data['photoUrl']?.toString() ?? '';
                      final granted =
                          service.state?.grantedControllerIds.contains(uid) ==
                              true;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF7C3AED),
                          backgroundImage:
                              photo.isNotEmpty ? NetworkImage(photo) : null,
                          child: photo.isEmpty
                              ? Text(name.isNotEmpty ? name[0] : 'م')
                              : null,
                        ),
                        title: Text(name,
                            style: const TextStyle(color: Colors.white)),
                        subtitle: Text(
                          granted ? 'لديه صلاحية التحكم' : 'مشاهدة فقط',
                          style: TextStyle(
                            color: granted
                                ? const Color(0xFF67E8F9)
                                : Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: () {
                            if (granted) {
                              service.revokeControl(uid);
                            } else {
                              service.grantControl(uid);
                            }
                          },
                          child: Text(
                            granted ? 'إلغاء' : 'منح',
                            style: const TextStyle(color: Color(0xFFE879F9)),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = duration.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}
