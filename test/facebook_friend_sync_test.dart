import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/services/facebook_friend_sync_service.dart';

void main() {
  group('Facebook friend sync parsing', () {
    test('extracts facebook ids and profile name from graph response', () {
      final result = FacebookFriendSyncService.parseGraphResponse({
        'id': '1001',
        'name': 'Alice',
        'friends': {
          'data': [
            {'id': '2001', 'name': 'Bob'},
            {'id': '2002', 'name': 'Carol'},
          ],
        },
      });

      expect(result.facebookId, '1001');
      expect(result.name, 'Alice');
      expect(result.friendIds, ['2001', '2002']);
    });

    test('handles missing friends gracefully', () {
      final result = FacebookFriendSyncService.parseGraphResponse({
        'id': '1001',
        'name': 'Alice',
      });

      expect(result.facebookId, '1001');
      expect(result.friendIds, isEmpty);
    });
  });
}
