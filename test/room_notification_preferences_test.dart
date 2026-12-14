import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/features/rooms/room_notification_preferences.dart';

void main() {
  group('RoomNotificationPreferences', () {
    test('defaults to enabled for all room events', () {
      final prefs = RoomNotificationPreferences.fromMap(const {});

      expect(prefs.enabled, isTrue);
      expect(prefs.shouldShow('welcome'), isTrue);
      expect(prefs.shouldShow('battle'), isTrue);
      expect(prefs.shouldShow('gift'), isTrue);
    });

    test('respects explicit toggles and welcome fallback', () {
      final prefs = RoomNotificationPreferences.fromMap({
        'customNotifications': {
          'enabled': true,
          'welcomeMessage': 'أهلاً بك في الغرفة 👑',
          'toggles': {
            'welcome': false,
            'battle': true,
            'gift': false,
          },
        }
      });

      expect(prefs.shouldShow('welcome'), isFalse);
      expect(prefs.shouldShow('battle'), isTrue);
      expect(prefs.shouldShow('gift'), isFalse);
      expect(
          prefs.resolvedWelcomeMessage('مرحباً بك'), 'أهلاً بك في الغرفة 👑');
    });
  });
}
