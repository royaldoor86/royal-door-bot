import 'package:cloud_firestore/cloud_firestore.dart';

class RoyalWatchVideoInfo {
  final String videoId;
  final String videoUrl;
  final String title;
  final String thumbnailUrl;
  final String channelTitle;

  const RoyalWatchVideoInfo({
    required this.videoId,
    required this.videoUrl,
    required this.title,
    required this.thumbnailUrl,
    required this.channelTitle,
  });
}

class RoyalWatchState {
  final bool active;
  final String videoId;
  final String videoUrl;
  final String title;
  final String thumbnailUrl;
  final String channelTitle;
  final String addedBy;
  final String addedByName;
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final String lastCommand;
  final String lastCommandId;
  final String lastCommandBy;
  final DateTime? updatedAt;
  final List<String> grantedControllerIds;

  const RoyalWatchState({
    this.active = false,
    this.videoId = '',
    this.videoUrl = '',
    this.title = '',
    this.thumbnailUrl = '',
    this.channelTitle = '',
    this.addedBy = '',
    this.addedByName = '',
    this.isPlaying = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.lastCommand = '',
    this.lastCommandId = '',
    this.lastCommandBy = '',
    this.updatedAt,
    this.grantedControllerIds = const [],
  });

  bool get hasVideo => active && videoId.isNotEmpty;

  int expectedPositionMs([DateTime? now]) {
    if (!isPlaying || updatedAt == null) return positionMs;
    final elapsed =
        (now ?? DateTime.now()).difference(updatedAt!).inMilliseconds;
    if (elapsed <= 0) return positionMs;
    final next = positionMs + elapsed;
    return durationMs > 0 ? next.clamp(0, durationMs) : next;
  }

  static int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  static String _string(dynamic value) => value?.toString() ?? '';

  static DateTime? _date(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return null;
  }

  static List<String> _stringList(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  factory RoyalWatchState.fromMap(Map<String, dynamic> map) {
    return RoyalWatchState(
      active: map['active'] == true,
      videoId: _string(map['videoId']),
      videoUrl: _string(map['videoUrl']),
      title: _string(map['title']),
      thumbnailUrl: _string(map['thumbnailUrl']),
      channelTitle: _string(map['channelTitle']),
      addedBy: _string(map['addedBy']),
      addedByName: _string(map['addedByName']),
      isPlaying: map['isPlaying'] == true,
      positionMs: _int(map['positionMs']),
      durationMs: _int(map['durationMs']),
      lastCommand: _string(map['lastCommand']),
      lastCommandId: _string(map['lastCommandId']),
      lastCommandBy: _string(map['lastCommandBy']),
      updatedAt: _date(map['updatedAt']),
      grantedControllerIds: _stringList(map['grantedControllerIds']),
    );
  }
}
