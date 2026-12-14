import 'package:flutter_test/flutter_test.dart';
import 'package:royaldoor/services/acoura_service.dart';

void main() {
  test('AcouraService stores access token and exposes mic state helpers', () async {
    AcouraService.setAccessToken('test-token');

    expect(AcouraService.accessToken, 'test-token');
    expect(AcouraService.isTokenConfigured, isTrue);
    expect(() => AcouraService.sendPlayerMicStateToAcoura(true), returnsNormally);
    expect(() => AcouraService.sendOpponentMicStateToAcoura(false), returnsNormally);
    expect(() => AcouraService.getPlayerMicStateFromAcoura(), returnsNormally);
    expect(() => AcouraService.getOpponentMicStateFromAcoura(), returnsNormally);
  });
}
