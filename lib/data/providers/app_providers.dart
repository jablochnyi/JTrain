import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/database/db_bootstrap.dart';
import '../../core/prefs/pre_db_prefs.dart';
import '../../core/security/app_lock_service.dart';
import '../../core/security/screen_capture_service.dart';
import '../repositories/backup_service.dart';
import '../repositories/workout_repository.dart';

final preDbPrefsServiceProvider = Provider<PreDbPrefsService>(
  (ref) => throw UnimplementedError('Must be overridden in main()'),
);

final screenCaptureServiceProvider = Provider<ScreenCaptureService>(
  (ref) => ScreenCaptureService(),
);

final appLockServiceProvider = Provider<AppLockService>(
  (ref) => AppLockService(),
);

class PreDbSettingsNotifier extends Notifier<PreDbSettings> {
  @override
  PreDbSettings build() => ref.watch(preDbPrefsServiceProvider).read();

  Future<void> setThemeMode(ThemeMode mode) async {
    await ref.read(preDbPrefsServiceProvider).setThemeMode(mode);
    state = state.copyWith(themeMode: mode);
  }

  Future<void> setAppLockEnabled(bool enabled) async {
    await ref.read(preDbPrefsServiceProvider).setAppLockEnabled(enabled);
    state = state.copyWith(appLockEnabled: enabled);
  }

  Future<void> setProtectScreenCapture(bool enabled) async {
    await ref.read(preDbPrefsServiceProvider).setProtectScreenCapture(enabled);
    await ref.read(screenCaptureServiceProvider).setProtected(enabled);
    state = state.copyWith(protectScreenCapture: enabled);
  }
}

final preDbSettingsProvider =
    NotifierProvider<PreDbSettingsNotifier, PreDbSettings>(
  PreDbSettingsNotifier.new,
);

final dbBootstrapProvider = Provider<DbBootstrap>((ref) => DbBootstrap());

class DatabaseStateNotifier extends AsyncNotifier<DbBootstrapState> {
  @override
  Future<DbBootstrapState> build() async {
    return ref.read(dbBootstrapProvider).openOrRecover();
  }

  Future<void> resetDatabase() async {
    final prev = state.value;
    if (prev is DbReady) {
      await prev.database.close();
    }
    state = const AsyncLoading();
    final db = await ref.read(dbBootstrapProvider).resetAndCreateFreshDatabase();
    state = AsyncData(DbReady(db));
  }

  Future<AppDatabase> prepareFreshDatabaseForRecoveryImport() async {
    final prev = state.value;
    if (prev is DbReady) {
      await prev.database.close();
    }
    return ref.read(dbBootstrapProvider).resetAndCreateFreshDatabase();
  }

  void setReady(AppDatabase db) {
    state = AsyncData(DbReady(db));
  }
}

final databaseStateProvider =
    AsyncNotifierProvider<DatabaseStateNotifier, DbBootstrapState>(
  DatabaseStateNotifier.new,
);

final appDatabaseProvider = Provider<AppDatabase?>((ref) {
  final state = ref.watch(databaseStateProvider).value;
  return state is DbReady ? state.database : null;
});

final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    throw StateError('Database is not ready yet.');
  }
  return WorkoutRepository(db);
});

final backupServiceProvider = Provider<BackupService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) {
    throw StateError('Database is not ready yet.');
  }
  return BackupService(db);
});

final domainSettingsProvider = StreamProvider<DomainSettings>((ref) {
  return ref.watch(workoutRepositoryProvider).watchDomainSettings();
});

final muscleGroupsProvider = StreamProvider<List<MuscleGroup>>((ref) {
  return ref.watch(workoutRepositoryProvider).watchMuscleGroups();
});

final exercisesProvider = StreamProvider<List<Exercise>>((ref) {
  return ref
      .watch(workoutRepositoryProvider)
      .watchExercises(includeArchived: true);
});

final plansProvider = StreamProvider<List<PlanWithDetails>>((ref) {
  return ref
      .watch(workoutRepositoryProvider)
      .watchPlans(includeArchived: true);
});

final activeSessionProvider = StreamProvider<WorkoutSession?>((ref) {
  return ref.watch(workoutRepositoryProvider).watchActiveSession();
});

final bodyWeightsProvider = StreamProvider<List<BodyWeight>>((ref) {
  return ref.watch(workoutRepositoryProvider).watchBodyWeights();
});

final allSessionsRevisionProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) return const Stream.empty();
  return db.customSelect(
    'SELECT COUNT(*) + COALESCE(MAX(u), 0) AS v FROM ('
    'SELECT updated_at_utc AS u FROM workout_sessions '
    'UNION ALL SELECT updated_at_utc AS u FROM session_exercises '
    'UNION ALL SELECT updated_at_utc AS u FROM set_entries'
    ')',
    readsFrom: {db.workoutSessions, db.sessionExercises, db.setEntries},
  ).watchSingle().map((row) => row.read<int>('v'));
});

final allSessionsProvider = FutureProvider<List<SessionWithDetails>>((ref) async {
  ref.watch(allSessionsRevisionProvider);
  final repo = ref.watch(workoutRepositoryProvider);
  return repo.getAllSessionsWithDetails();
});

final sessionDetailsProvider =
    StreamProvider.family<SessionWithDetails?, String>((ref, sessionId) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) return const Stream.empty();
  final repo = ref.watch(workoutRepositoryProvider);
  return db.customSelect(
    'SELECT COALESCE(MAX(updated_at_utc), 0) AS m FROM ('
    'SELECT updated_at_utc FROM workout_sessions WHERE id = ? '
    'UNION ALL '
    'SELECT updated_at_utc FROM session_exercises WHERE session_id = ? '
    'UNION ALL '
    'SELECT st.updated_at_utc FROM set_entries st '
    'INNER JOIN session_exercises se ON se.id = st.session_exercise_id '
    'WHERE se.session_id = ?'
    ')',
    variables: [
      Variable.withString(sessionId),
      Variable.withString(sessionId),
      Variable.withString(sessionId),
    ],
    readsFrom: {db.workoutSessions, db.sessionExercises, db.setEntries},
  ).watchSingle().asyncMap((_) => repo.getSessionDetails(sessionId));
});

final previousExerciseResultProvider = FutureProvider.family<
    PreviousExerciseResult?, ({String exerciseId, String? excludeSessionId})>(
  (ref, args) async {
    ref.watch(allSessionsRevisionProvider);
    final repo = ref.watch(workoutRepositoryProvider);
    return repo.getPreviousExerciseResult(
      exerciseId: args.exerciseId,
      excludeSessionId: args.excludeSessionId,
    );
  },
);

final calendarRevisionProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  if (db == null) return const Stream.empty();
  return db.customSelect(
    'SELECT COUNT(*) + COALESCE(MAX(u), 0) AS v FROM ('
    'SELECT updated_at_utc AS u FROM workout_schedules '
    'UNION ALL SELECT updated_at_utc AS u FROM schedule_exceptions '
    'UNION ALL SELECT updated_at_utc AS u FROM workout_sessions '
    'UNION ALL SELECT updated_at_utc AS u FROM body_weights'
    ')',
    readsFrom: {
      db.workoutSchedules,
      db.scheduleExceptions,
      db.workoutSessions,
      db.bodyWeights,
    },
  ).watchSingle().map((r) => r.read<int>('v'));
});
