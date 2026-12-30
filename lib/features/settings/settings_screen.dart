import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/enums.dart';
import '../../core/security/backup_crypto.dart';
import '../../data/providers/app_providers.dart';
import '../plans/exercises_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  Future<void> _toggleAppLock(bool enable) async {
    if (!enable) {
      await ref.read(preDbSettingsProvider.notifier).setAppLockEnabled(false);
      return;
    }
    final res = await ref.read(appLockServiceProvider).authenticate(
          localizedReason: 'Подтвердите включение блокировки входа',
        );
    if (!mounted) return;
    if (res.authenticated) {
      await ref.read(preDbSettingsProvider.notifier).setAppLockEnabled(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message ?? 'Не удалось включить блокировку входа.',
          ),
        ),
      );
    }
  }

  Future<void> _exportJson() async {
    final pwdCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Экспорт JSON-бэкапа'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Оставьте поле пустым для обычного JSON или задайте пароль '
              'для шифрования (PBKDF2 + AES-256-GCM).',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pwdCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Пароль (необязательно)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Экспортировать'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final pwd = pwdCtrl.text.isEmpty ? null : pwdCtrl.text;
      final jsonStr = await ref.read(backupServiceProvider).exportJson(
            password: pwd,
          );
      final dir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final file = File(p.join(dir.path, 'jtrain_backup_$ts.json'));
      await file.writeAsString(jsonStr, encoding: utf8);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Резервная копия JTrain',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка экспорта: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importJson() async {
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Выберите JSON-бэкап JTrain',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (picked == null || picked.path == null) return;
      final content = await File(picked.path!).readAsString(encoding: utf8);
      final backupSvc = ref.read(backupServiceProvider);

      String? password;
      if (backupSvc.isJsonBackupEncrypted(content)) {
        if (!mounted) return;
        final ctrl = TextEditingController();
        password = await showDialog<String>(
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
                child: const Text('Далее'),
              ),
            ],
          ),
        );
        if (password == null || password.isEmpty) return;
      }

      if (!mounted) return;
      final strategy = await showDialog<ImportStrategy>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Стратегия импорта'),
          content: const Text(
            'Слияние сохраняет более новые записи по updated_at_utc. '
            'Полная замена очистит текущую БД перед импортом.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, ImportStrategy.replaceAll),
              child: const Text('Полная замена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, ImportStrategy.merge),
              child: const Text('Слияние'),
            ),
          ],
        ),
      );
      if (strategy == null) return;

      final report = await backupSvc.importJson(
        jsonContent: content,
        password: password,
        strategy: strategy,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Импортировано: трен. ${report.sessionsImported}, '
            'планов ${report.plansImported}, упр. ${report.exercisesImported}, '
            'замеров веса ${report.bodyWeightsImported}',
          ),
        ),
      );
    } on BackupCryptoException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка импорта: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportCsv({required bool workouts}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Внимание: открытый формат'),
        content: const Text(
          'CSV-файл не зашифрован и не защищён паролем. '
          'Любой, кто получит этот файл, сможет прочитать данные тренировок и веса.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Понятно, экспортировать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final svc = ref.read(backupServiceProvider);
      final csvStr = workouts
          ? await svc.exportWorkoutsCsv()
          : await svc.exportBodyWeightsCsv();
      final dir = await getTemporaryDirectory();
      final name = workouts ? 'jtrain_workouts.csv' : 'jtrain_body_weights.csv';
      final file = File(p.join(dir.path, name));
      await file.writeAsString(csvStr, encoding: utf8);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: workouts ? 'Тренировки JTrain (CSV)' : 'Вес тела JTrain (CSV)',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка экспорта CSV: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preDb = ref.watch(preDbSettingsProvider);
    final domain = ref.watch(domainSettingsProvider).value;
    final repo = ref.read(workoutRepositoryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Внешний вид',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.light, label: Text('Светлая')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Тёмная')),
              ButtonSegment(value: ThemeMode.system, label: Text('Система')),
            ],
            selected: {preDb.themeMode},
            onSelectionChanged: (s) =>
                ref.read(preDbSettingsProvider.notifier).setThemeMode(s.first),
          ),
          const SizedBox(height: 20),
          Text(
            'Тренировки и расчёты',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Порог «забытой» сессии'),
                  subtitle: Text(
                    'Напоминать через ${domain?.forgottenSessionThresholdHours ?? 12} ч',
                  ),
                  trailing: DropdownButton<int>(
                    value: domain?.forgottenSessionThresholdHours ?? 12,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 6, child: Text('6 ч')),
                      DropdownMenuItem(value: 12, child: Text('12 ч')),
                      DropdownMenuItem(value: 18, child: Text('18 ч')),
                      DropdownMenuItem(value: 24, child: Text('24 ч')),
                    ],
                    onChanged: (v) {
                      if (v != null) repo.setForgottenSessionThresholdHours(v);
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.fitness_center),
                  title: const Text('Справочник упражнений'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ExercisesScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Безопасность',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Блокировка входа (биометрия / PIN)'),
                  value: preDb.appLockEnabled,
                  onChanged: _toggleAppLock,
                ),
                const Divider(),
                SwitchListTile(
                  title: const Text('Защита экрана от скриншотов и записи'),
                  subtitle: const Text(
                    'Android: FLAG_SECURE · iOS: скрытие в фоне и при записи',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: preDb.protectScreenCapture,
                  onChanged: (v) => ref
                      .read(preDbSettingsProvider.notifier)
                      .setProtectScreenCapture(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Резервное копирование',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text('Экспорт JSON-бэкапа'),
                  subtitle: const Text('Опциональное шифрование паролем'),
                  onTap: _busy ? null : _exportJson,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.upload),
                  title: const Text('Импорт JSON-бэкапа'),
                  subtitle: const Text('Слияние по UUID или полная замена'),
                  onTap: _busy ? null : _importJson,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Экспорт тренировок (CSV)'),
                  subtitle: const Text('Открытый текст, без пароля'),
                  onTap: _busy ? null : () => _exportCsv(workouts: true),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.monitor_weight_outlined),
                  title: const Text('Экспорт веса тела (CSV)'),
                  subtitle: const Text('Открытый текст, без пароля'),
                  onTap: _busy ? null : () => _exportCsv(workouts: false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'База данных зашифрована с помощью SQLite3MultipleCiphers.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
