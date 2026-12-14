import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/services/firestore_service.dart';

void main() {
  test('normalizeVisitedRoomIds extracts non-empty ids from user data', () {
    final ids = FirestoreService.normalizeVisitedRoomIds({
      'visitedRooms': ['room-1', '', 'room-2', 42],
    });

    expect(ids, ['room-1', 'room-2']);
  });
}
