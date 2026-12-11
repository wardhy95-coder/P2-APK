import 'package:flutter_test/flutter_test.dart';
import 'package:pos_apk/auth_local/service/auth_service.dart';

void main() {
  test('PIN hash is salted and verifies the PIN without exposing it', () async {
    final firstHash = await AuthService.hashPin('123456');
    final secondHash = await AuthService.hashPin('123456');

    expect(firstHash, isNot(secondHash));
    expect(firstHash, startsWith('pbkdf2-sha256:'));
    expect(AuthService.verifyPinHash('123456', firstHash), isTrue);
    expect(AuthService.verifyPinHash('654321', firstHash), isFalse);
  });
}
