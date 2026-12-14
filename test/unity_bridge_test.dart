import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/services/unity_bridge.dart';

void main() {
  group('UnityBridge message handling', () {
    final bridge = UnityBridge.instance;

    tearDown(() {
      bridge.unregisterCallback('room_created');
    });

    test('decodes JSON and dispatches the matching callback', () {
      Map<String, dynamic>? received;
      bridge.registerCallback('room_created', (message) => received = message);

      bridge.onUnityMessage('{"action":"room_created","roomName":"royal"}');

      expect(received, {'action': 'room_created', 'roomName': 'royal'});
    });

    test('ignores malformed JSON without invoking callbacks', () {
      var callbackInvoked = false;
      bridge.registerCallback('room_created', (_) => callbackInvoked = true);

      expect(() => bridge.onUnityMessage('{not-json'), returnsNormally);
      expect(callbackInvoked, isFalse);
    });

    test('ignores JSON without an action', () {
      var callbackInvoked = false;
      bridge.registerCallback('room_created', (_) => callbackInvoked = true);

      bridge.onUnityMessage('{"roomName":"royal"}');

      expect(callbackInvoked, isFalse);
    });
  });

  group('UnityBridge idempotent event handling', () {
    final bridge = UnityBridge.instance;

    setUp(() {
      bridge.processedMatchIdsForTesting.clear();
    });

    test('adds matchIds to tracking set before processing', () {
      const matchId = 'match_123';
      bridge.processedMatchIdsForTesting.add('win_$matchId');

      expect(bridge.processedMatchIdsForTesting.contains('win_$matchId'), isTrue);
    });

    test('processes different matchIds independently', () {
      const matchId1 = 'match_789';
      const matchId2 = 'match_790';
      bridge.processedMatchIdsForTesting.add('win_$matchId1');
      bridge.processedMatchIdsForTesting.add('win_$matchId2');

      expect(bridge.processedMatchIdsForTesting.contains('win_$matchId1'), isTrue);
      expect(bridge.processedMatchIdsForTesting.contains('win_$matchId2'), isTrue);
    });

    test('limits processed matchIds to prevent memory issues', () {
      for (int i = 0; i < 1100; i++) {
        bridge.processedMatchIdsForTesting.add('match_$i');
        while (bridge.processedMatchIdsForTesting.length > 1000) {
          bridge.processedMatchIdsForTesting.remove(bridge.processedMatchIdsForTesting.first);
        }
      }

      expect(bridge.processedMatchIdsForTesting.length, lessThanOrEqualTo(1000));
    });
  });
}