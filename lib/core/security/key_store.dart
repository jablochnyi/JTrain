import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class KeyStore {
  KeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: false,
                migrateWithBackup: false,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  static const _dbKeyName = 'jtrain_db_encryption_key_v1';
  final FlutterSecureStorage _storage;

  Future<String?> readKey() async {
    try {
      return await _storage.read(key: _dbKeyName);
    } catch (_) {
      return null;
    }
  }

  Future<String> generateAndSaveKey() async {
    final key = generate256BitHexKey();
    await _storage.write(key: _dbKeyName, value: key);
    return key;
  }

  Future<void> deleteKey() async {
    try {
      await _storage.delete(key: _dbKeyName);
    } catch (_) {
      // Ignore if keystore entry is already unavailable/corrupted.
    }
  }

  static String generate256BitHexKey() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }
}
