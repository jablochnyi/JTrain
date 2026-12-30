import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/database/db_bootstrap.dart';
import 'core/theme/mono_theme.dart';
import 'data/providers/app_providers.dart';
import 'features/lock/lock_gate_screen.dart';
import 'features/recovery/db_recovery_screen.dart';
import 'features/shell/home_shell.dart';

class JTrainApp extends ConsumerStatefulWidget {
  const JTrainApp({super.key});

  @override
  ConsumerState<JTrainApp> createState() => _JTrainAppState();
}

class _JTrainAppState extends ConsumerState<JTrainApp>
    with WidgetsBindingObserver {
  bool _unlocked = false;
  bool _initialLockChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final preDb = ref.read(preDbSettingsProvider);
      ref
          .read(screenCaptureServiceProvider)
          .setProtected(preDb.protectScreenCapture);
      if (!preDb.appLockEnabled) {
        setState(() {
          _unlocked = true;
          _initialLockChecked = true;
        });
      } else {
        setState(() => _initialLockChecked = true);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final lockEnabled = ref.read(preDbSettingsProvider).appLockEnabled;
      if (lockEnabled) {
        setState(() => _unlocked = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preDb = ref.watch(preDbSettingsProvider);
    final dbStateAsync = ref.watch(databaseStateProvider);

    Widget home;
    if (!_initialLockChecked) {
      home = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (preDb.appLockEnabled && !_unlocked) {
      home = LockGateScreen(
        onUnlocked: () => setState(() => _unlocked = true),
      );
    } else {
      home = dbStateAsync.when(
        loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => DbRecoveryScreen(
          reason: 'Ошибка инициализации базы данных: $e',
        ),
        data: (state) => switch (state) {
          DbReady() => const HomeShell(),
          DbRecoveryRequired(:final reason) =>
            DbRecoveryScreen(reason: reason),
        },
      );
    }

    return MaterialApp(
      title: 'JTrain',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      themeMode: preDb.themeMode,
      theme: MonoTheme.light(),
      darkTheme: MonoTheme.dark(),
      home: home,
    );
  }
}
