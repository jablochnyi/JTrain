import 'package:flutter_test/flutter_test.dart';
import 'package:jtrain_v2/core/security/backup_crypto.dart';

void main() {
  group('BackupCrypto', () {
    test('round-trips plaintext envelope', () async {
      final payload = {'hello': 'world', 'count': 42};
      final env = await BackupCrypto.wrapPayload(
        payload: payload,
        schemaVersion: 1,
      );
      expect(BackupCrypto.isEncryptedEnvelope(env), false);
      final out = await BackupCrypto.unwrapPayload(envelope: env);
      expect(out, payload);
    });

    test('round-trips encrypted envelope with PBKDF2 + AES-256-GCM', () async {
      final payload = {
        'sessions': [
          {'id': 'abc', 'name': 'Грудь'},
        ],
      };
      final env = await BackupCrypto.wrapPayload(
        payload: payload,
        schemaVersion: 1,
        password: 'strong-password-123',
        iterations: 1000,
      );
      expect(BackupCrypto.isEncryptedEnvelope(env), true);
      expect(env['kdf'], 'pbkdf2-hmac-sha256');
      expect(env['cipher'], 'aes-256-gcm');

      final out = await BackupCrypto.unwrapPayload(
        envelope: env,
        password: 'strong-password-123',
      );
      expect(out, payload);

      await expectLater(
        () => BackupCrypto.unwrapPayload(
          envelope: env,
          password: 'wrong-password',
        ),
        throwsA(isA<BackupCryptoException>()),
      );
    });
  });
}
