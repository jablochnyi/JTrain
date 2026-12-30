import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../security/key_store.dart';
import 'app_database.dart';

sealed class DbBootstrapState {
  const DbBootstrapState();
}

final class DbReady extends DbBootstrapState {
  const DbReady(this.database);
  final AppDatabase database;
}

final class DbRecoveryRequired extends DbBootstrapState {
  const DbRecoveryRequired(this.reason);
  final String reason;
}

class DbBootstrap {
  DbBootstrap({KeyStore? keyStore}) : _keyStore = keyStore ?? KeyStore();

  static const dbFileName = 'jtrain_encrypted.sqlite';
  final KeyStore _keyStore;

  Future<File> _resolveDbFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, dbFileName));
  }

  Future<DbBootstrapState> openOrRecover() async {
    final file = await _resolveDbFile();
    final exists = await file.exists();
    final key = await _keyStore.readKey();

    if (!exists) {
      final activeKey = key ?? await _keyStore.generateAndSaveKey();
      final db = AppDatabase.encryptedFile(file, key: activeKey);
      await db.verifyReadable();
      return DbReady(db);
    }

    if (key == null || key.isEmpty) {
      return const DbRecoveryRequired(
        'Найден файл локальной базы данных, но ключ шифрования в '
        'хранилище устройства отсутствует.',
      );
    }

    AppDatabase? db;
    try {
      db = AppDatabase.encryptedFile(file, key: key);
      await db.verifyReadable();
      return DbReady(db);
    } catch (_) {
      await db?.close();
      return const DbRecoveryRequired(
        'Не удалось расшифровать локальную базу данных текущим ключом. '
        'Возможно, ключ был сброшен при восстановлении или переносе устройства.',
      );
    }
  }

  Future<AppDatabase> resetAndCreateFreshDatabase() async {
    final file = await _resolveDbFile();
    if (await file.exists()) {
      await file.delete();
    }
    for (final suffix in ['-wal', '-shm', '-journal']) {
      final sidecar = File('${file.path}$suffix');
      if (await sidecar.exists()) {
        await sidecar.delete();
      }
    }
    await _keyStore.deleteKey();
    final newKey = await _keyStore.generateAndSaveKey();
    final db = AppDatabase.encryptedFile(file, key: newKey);
    await db.verifyReadable();
    return db;
  }
}
