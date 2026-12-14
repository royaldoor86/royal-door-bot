import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/features/rooms/room_event_feedback.dart';

void main() {
  group('RoomEventFeedback', () {
    test('maps welcome, battle and gift events to the expected assets', () {
      expect(RoomEventFeedback.assetFor('welcome'), 'sounds/royal.mp3');
      expect(RoomEventFeedback.assetFor('battle'),
          'sounds/crowd-cheer-406646.mp3');
      expect(RoomEventFeedback.assetFor('gift'), 'sounds/gift.wav');
    });

    test('falls back to the default asset for unknown events', () {
      expect(RoomEventFeedback.assetFor('unknown'), 'sounds/notification.mp3');
    });
  });
}
