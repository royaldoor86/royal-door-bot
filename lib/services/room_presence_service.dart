import 'package:flutter/material.dart';

class RoomPresenceService with WidgetsBindingObserver {
  static final RoomPresenceService _instance = RoomPresenceService._internal();
  factory RoomPresenceService() => _instance;
  RoomPresenceService._internal();

  OverlayEntry? _overlayEntry;
  VoidCallback? _onAppPaused;

  bool get isMinimized => _overlayEntry != null;

  void minimizeRoom(
      BuildContext context, String roomId, String roomName, String? roomImage,
      {required VoidCallback onRoomTap, VoidCallback? onAppPaused}) {
    if (_overlayEntry != null) return;

    _onAppPaused = onAppPaused;
    _overlayEntry = OverlayEntry(
      builder: (context) => _MinimizedRoomFloatingIcon(
        roomId: roomId,
        roomName: roomName,
        roomImage: roomImage,
        onTap: () {
          closeMinimized();
          onRoomTap();
        },
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);
    WidgetsBinding.instance.addObserver(this);
  }

  void closeMinimized() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    _onAppPaused = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_overlayEntry == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // وضع التطبيق في الخلفية: طرد كامل من الغرفة حتى في وضع الاحتفاظ
      final callback = _onAppPaused;
      closeMinimized();
      callback?.call();
    }
  }
}

class _MinimizedRoomFloatingIcon extends StatefulWidget {
  final String roomId;
  final String roomName;
  final String? roomImage;
  final VoidCallback onTap;

  const _MinimizedRoomFloatingIcon({
    required this.roomId,
    required this.roomName,
    this.roomImage,
    required this.onTap,
  });

  @override
  State<_MinimizedRoomFloatingIcon> createState() =>
      _MinimizedRoomFloatingIconState();
}

class _MinimizedRoomFloatingIconState extends State<_MinimizedRoomFloatingIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  Offset _offset = const Offset(20, 100);

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(vsync: this, duration: const Duration(seconds: 5))
          ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: _offset.dx,
      top: _offset.dy,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _offset += details.delta;
          });
        },
        onTap: widget.onTap,
        child: RotationTransition(
          turns: _controller,
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.cyanAccent, width: 2),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 10)
              ],
              image: DecorationImage(
                image:
                    (widget.roomImage != null && widget.roomImage!.isNotEmpty)
                        ? NetworkImage(widget.roomImage!)
                        : const AssetImage('assets/images/room_global.jpg')
                            as ImageProvider,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
