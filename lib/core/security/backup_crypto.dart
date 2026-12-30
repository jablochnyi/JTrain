import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class BackupCryptoException implements Exception {
  const BackupCryptoException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BackupCrypto {
  static const int formatVersion = 1;
  static const int defaultIterations = 120000;
  static const String cipherName = 'aes-256-gcm';
  static const String kdfName = 'pbkdf2-hmac-sha256';

  static final AesGcm _aesGcm = AesGcm.with256bits();

  static List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }

  static Future<Map<String, dynamic>> wrapPayload({
    required Map<String, dynamic> payload,
    required int schemaVersion,
    String? password,
    int iterations = defaultIterations,
  }) async {
    final isEncrypted = password != null && password.isNotEmpty;
    if (!isEncrypted) {
      return {
        'format_version': formatVersion,
        'schema_version': schemaVersion,
        'encrypted': false,
        'exported_at_utc': DateTime.now().toUtc().millisecondsSinceEpoch,
        'payload': payload,
      };
    }

    final salt = _randomBytes(16);
    final pbkdf2 = Pbkdf2.hmacSha256(iterations: iterations, bits: 256);
    final secretKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final clearText = jsonEncode(payload);
    final box = await _aesGcm.encryptString(
      clearText,
      secretKey: secretKey,
    );

    return {
      'format_version': formatVersion,
      'schema_version': schemaVersion,
      'encrypted': true,
      'exported_at_utc': DateTime.now().toUtc().millisecondsSinceEpoch,
      'kdf': kdfName,
      'kdf_params': {'iterations': iterations, 'bits': 256},
      'salt': base64Encode(salt),
      'cipher': cipherName,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  static bool isEncryptedEnvelope(Map<String, dynamic> envelope) {
    return envelope['encrypted'] == true;
  }

  static Future<Map<String, dynamic>> unwrapPayload({
    required Map<String, dynamic> envelope,
    String? password,
  }) async {
    final fv = envelope['format_version'];
    if (fv is! int || fv > formatVersion) {
      throw BackupCryptoException(
        'Неподдерживаемая версия формата бэкапа: $fv',
      );
    }

    final encrypted = envelope['encrypted'] == true;
    if (!encrypted) {
      final rawPayload = envelope['payload'];
      if (rawPayload is! Map<String, dynamic>) {
        throw const BackupCryptoException('Повреждённый payload бэкапа.');
      }
      return rawPayload;
    }

    if (password == null || password.isEmpty) {
      throw const BackupCryptoException(
        'Бэкап зашифрован. Укажите пароль для расшифровки.',
      );
    }

    if (envelope['kdf'] != kdfName || envelope['cipher'] != cipherName) {
      throw BackupCryptoException(
        'Неподдерживаемый алгоритм шифрования: '
        '${envelope['kdf']} / ${envelope['cipher']}',
      );
    }

    try {
      final kdfParams = envelope['kdf_params'] as Map<String, dynamic>;
      final iterations = (kdfParams['iterations'] as num).toInt();
      final bits = (kdfParams['bits'] as num).toInt();
      final salt = base64Decode(envelope['salt'] as String);
      final nonce = base64Decode(envelope['nonce'] as String);
      final cipherText = base64Decode(envelope['ciphertext'] as String);
      final macBytes = base64Decode(envelope['mac'] as String);

      final pbkdf2 = Pbkdf2.hmacSha256(iterations: iterations, bits: bits);
      final secretKey = await pbkdf2.deriveKeyFromPassword(
        password: password,
        nonce: salt,
      );
      final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
      final clearJson = await _aesGcm.decryptString(box, secretKey: secretKey);
      final decoded = jsonDecode(clearJson);
      if (decoded is! Map<String, dynamic>) {
        throw const BackupCryptoException('Некорректный формат данных бэкапа.');
      }
      return decoded;
    } on SecretBoxAuthenticationError {
      throw const BackupCryptoException(
        'Неверный пароль или файл бэкапа повреждён.',
      );
    } on BackupCryptoException {
      rethrow;
    } catch (e) {
      throw BackupCryptoException('Ошибка чтения бэкапа: $e');
    }
  }
}
