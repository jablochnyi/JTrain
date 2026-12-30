import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/security/backup_crypto.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/backup_service.dart';

class DbRecoveryScreen extends ConsumerStatefulWidget {
  const DbRecoveryScreen({super.key, required this.reason});
  final String reason;

  @override
  ConsumerState<DbRecoveryScreen> createState() => _DbRecoveryScreenState();
}

class _DbRecoveryScreenState extends ConsumerState<DbRecoveryScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _resetDatabase() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Создать новую базу данных?'),
        content: const Text(
          'Локальный зашифрованный файл будет полностью перезаписан и '
          'недоступные данные будут утеряны. Продолжить?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Создать пустую БД'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(databaseStateProvider.notifier).resetDatabase();
    } catch (e) {
      if (mounted) setState(() => _error = 'Ошибка создания БД: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importBackup() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Выберите JSON-бэкап JTrain',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (picked == null) return;
      final path = picked.path;
      String content;
      if (path != null) {
        content = await File(path).readAsString(encoding: utf8);
      } else {
        throw const BackupCryptoException('Не удалось прочитать файл бэкапа.');
      }

      String? password;
      final decoded = jsonDecode(content);
      if (decoded is Map<String, dynamic> &&
          BackupCrypto.isEncryptedEnvelope(decoded)) {
        if (!mounted) return;
        password = await _askPasswordDialog();
        if (password == null || password.isEmpty) return;
      }

      // Validate decryption before overwriting the DB file.
      if (decoded is Map<String, dynamic>) {
        await BackupCrypto.unwrapPayload(envelope: decoded, password: password);
      } else {
        throw const BackupCryptoException('Файл не является корректным JSON.');
      }

      final freshDb = await ref
          .read(databaseStateProvider.notifier)
          .prepareFreshDatabaseForRecoveryImport();
      final backupService = BackupService(freshDb);
      await backupService.importJson(
        jsonContent: content,
        password: password,
        strategy: ImportStrategy.replaceAll,
      );
      ref.read(databaseStateProvider.notifier).setReady(freshDb);
    } on BackupCryptoException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Ошибка восстановления: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPasswordDialog() async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Пароль резервной копии'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Пароль'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Расшифровать'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Восстановление доступа')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 16),
              Text(
                'Не удалось открыть локальную базу данных',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(widget.reason, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: const Text(
                  'Если у вас есть JSON-бэкап (с паролем или без), '
                  'импортируйте его. Иначе можно создать новую пустую базу данных.',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: theme.colorScheme.primary),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(_error!),
                ),
              ],
              const Spacer(),
              FilledButton.icon(
                onPressed: _busy ? null : _importBackup,
                icon: const Icon(Icons.upload_file),
                label: Text(_busy ? 'Подождите...' : 'Импортировать JSON-бэкап'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy ? null : _resetDatabase,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Создать новую пустую БД'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
