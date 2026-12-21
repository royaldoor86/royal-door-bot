import 'package:flutter/material.dart';
import 'rooms/widgets/gift_animation_widget.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:royaldoor/services/effects/effects_coordinator.dart';

class VoiceRoomGiftLogic {
  final String roomId;
  final BuildContext context;
  
  final List<Map<String, dynamic>> _giftQueue = [];
  bool _isGiftPlaying = false;

  VoiceRoomGiftLogic({required this.roomId, required this.context});

  void queueGift(Map<String, dynamic> giftData) {
    final eventId = giftData['eventId']?.toString() ??
        giftData['giftEventId']?.toString();
    if (EffectsCoordinator.instance.isDuplicateEvent(eventId)) return;
    EffectsCoordinator.instance.markEventPlayed(eventId);

    final playAt = _parsePlayAt(giftData['playAt']);
    final delay = playAt == null
        ? Duration.zero
        : playAt.add(const Duration(milliseconds: 900)).difference(DateTime.now());
    if (delay > Duration.zero) {
      Future.delayed(delay, () {
        if (!context.mounted) return;
        _giftQueue.add(giftData);
        _playNextGift();
      });
      return;
    }
    _giftQueue.add(giftData);
    _playNextGift();
  }

  DateTime? _parsePlayAt(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  void _playNextGift() {
    if (_isGiftPlaying || _giftQueue.isEmpty) return;

    _isGiftPlaying = true;
    final data = _giftQueue.removeAt(0);
    final giftType = data['giftType']?.toString();
    final giftImageUrl = data['giftImageUrl']?.toString() ?? '';
    final storedVideoUrl = data['giftVideoUrl']?.toString() ?? '';
    final giftVideoUrl = storedVideoUrl.isNotEmpty
      ? storedVideoUrl
      : (giftType == 'video' ? giftImageUrl : null);

    DateTime? playAt;
    final rawPlayAt = data['playAt'];
    if (rawPlayAt is Timestamp) {
      playAt = rawPlayAt.toDate();
    } else if (rawPlayAt is DateTime) {
      playAt = rawPlayAt;
    } else if (rawPlayAt is int) {
      playAt = DateTime.fromMillisecondsSinceEpoch(rawPlayAt);
    } else if (rawPlayAt is String) {
      playAt = DateTime.tryParse(rawPlayAt);
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      builder: (ctx) => RoyalGiftAnimation(
        giftName: data['giftName'] ?? '',
        giftImageUrl: giftImageUrl,
        giftVideoUrl: giftVideoUrl,
        senderName: data['senderName'] ?? '',
        receiverName: data['receiverName'] ?? '',
        count: data['count'] ?? 1,
        giftType: giftType,
        soundUrl: data['soundUrl'],
        effectId: data['effectId']?.toString(),
        effectVersion: _toInt(data['effectVersion'] ?? data['version']),
        eventId: data['eventId']?.toString() ?? data['giftEventId']?.toString(),
        playAt: playAt,
        effectRaw: Map<String, dynamic>.from(data),
        onComplete: () {
          if (ctx.mounted) Navigator.pop(ctx);
          _isGiftPlaying = false;
          _playNextGift();
        },
      ),
    );
  }

  int? _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }
}
