import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../constants/enums.dart';
import '../utils/date_utils.dart';
import 'seed_data.dart';
import 'tables.dart';

part 'app_database.g.dart';

const int currentSchemaVersion = 1;

bool _debugCheckHasCipher(sqlite.Database database) {
  return database.select('PRAGMA cipher;').isNotEmpty;
}

String _escapeSqlString(String source) => source.replaceAll("'", "''");

@DriftDatabase(
  tables: [
    MuscleGroups,
    Exercises,
    WorkoutPlans,
    WorkoutPlanItems,
    WorkoutSchedules,
    ScheduleExceptions,
    WorkoutSessions,
    SessionExercises,
    SetEntries,
    BodyWeights,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  factory AppDatabase.encryptedFile(File file, {required String key}) {
    final escapedKey = _escapeSqlString(key);
    return AppDatabase(
      NativeDatabase.createInBackground(
        file,
        setup: (rawDb) {
          assert(
            _debugCheckHasCipher(rawDb),
            'SQLite3MultipleCiphers is not active! Check pubspec hooks.',
          );
          rawDb.execute("PRAGMA key = '$escapedKey';");
          rawDb.execute('PRAGMA foreign_keys = ON;');
        },
      ),
    );
  }

  factory AppDatabase.inMemory() {
    return AppDatabase(
      NativeDatabase.memory(
        setup: (rawDb) {
          rawDb.execute('PRAGMA foreign_keys = ON;');
        },
      ),
    );
  }

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedBuiltinData();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
        onUpgrade: (m, from, to) async {
          // Future schema migrations go here.
        },
      );

  Future<void> seedBuiltinData() async {
    final now = nowUtcMs();
    await batch((b) {
      b.insertAllOnConflictUpdate(
        muscleGroups,
        [
          for (final g in builtinMuscleGroups)
            MuscleGroupsCompanion.insert(
              id: g.id,
              name: g.name,
              sortOrder: g.sortOrder,
              isBuiltin: const Value(true),
              updatedAtUtc: now,
            ),
        ],
      );
      b.insertAllOnConflictUpdate(
        exercises,
        [
          for (final ex in builtinExercises)
            ExercisesCompanion.insert(
              id: ex.id,
              name: ex.name,
              defaultMuscleGroupId: ex.muscleGroupId,
              trackingType: ex.trackingType.dbValue,
              loadMode: Value(ex.loadMode.dbValue),
              isBuiltin: const Value(true),
              isArchived: const Value(false),
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
        ],
      );
      b.insertAllOnConflictUpdate(
        appSettings,
        [
          AppSettingsCompanion.insert(
            key: AppSettingKeys.forgottenSessionThresholdHours,
            value: '12',
            updatedAtUtc: now,
          ),
        ],
      );
    });
  }

  /// Verifies the encrypted DB can actually be queried with the active key.
  Future<void> verifyReadable() async {
    await customSelect('SELECT count(*) AS c FROM sqlite_master;').getSingle();
  }
}
