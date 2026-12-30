import 'package:flutter_test/flutter_test.dart';
import 'package:jtrain_v2/core/constants/enums.dart';
import 'package:jtrain_v2/core/database/app_database.dart';
import 'package:jtrain_v2/core/database/seed_data.dart';
import 'package:jtrain_v2/data/repositories/backup_service.dart';
import 'package:jtrain_v2/data/repositories/workout_repository.dart';

void main() {
  late AppDatabase db;
  late WorkoutRepository repo;

  setUp(() {
    db = AppDatabase.inMemory();
    repo = WorkoutRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('seeds builtin muscle groups, exercises, and default settings',
      () async {
    final groups = await repo.getMuscleGroups();
    final settings = await repo.getDomainSettings();
    expect(groups.length, builtinMuscleGroups.length);
    expect(settings.forgottenSessionThresholdHours, 12);
  });

  test('preserves exercise snapshots after modifying source exercise',
      () async {
    final ex = builtinExercises.first;
    final groups = await repo.getMuscleGroups();
    final planId = await repo.savePlan(
      name: 'База',
      primaryMuscleGroupId: groups.first.id,
      items: [
        PlanItemDraft(
          exerciseId: ex.id,
          targetSets: 2,
          targetRepsOrSec: 10,
        ),
      ],
    );

    final sid = await repo.startSessionFromPlan(planId: planId);
    await repo.updateExercise(
      id: ex.id,
      name: 'Переименовано',
      muscleGroupId: groups.first.id,
      trackingType: TrackingType.weightReps,
      loadMode: LoadMode.perHandPair,
    );

    final details = await repo.getSessionDetails(sid);
    expect(details, isNotNull);
    expect(details!.exercises.first.exercise.exerciseNameSnapshot, ex.name);
    expect(
      details.exercises.first.exercise.loadModeSnapshot,
      LoadMode.single.dbValue,
    );
  });

  test('exports and re-imports encrypted JSON backup with merge/replace',
      () async {
    final groups = await repo.getMuscleGroups();
    await repo.upsertBodyWeight(measuredDate: '2026-12-20', weightKg: 81.5);
    await repo.savePlan(
      name: 'Фулбоди',
      primaryMuscleGroupId: groups.first.id,
      items: [
        PlanItemDraft(
          exerciseId: builtinExercises.first.id,
          targetSets: 3,
          targetRepsOrSec: 8,
        ),
      ],
    );

    final backupSvc = BackupService(db);
    final json = await backupSvc.exportJson(password: 'pw123');
    expect(backupSvc.isJsonBackupEncrypted(json), true);

    final db2 = AppDatabase.inMemory();
    try {
      final backup2 = BackupService(db2);
      final report = await backup2.importJson(
        jsonContent: json,
        password: 'pw123',
        strategy: ImportStrategy.replaceAll,
      );
      expect(report.plansImported, 1);
      expect(report.bodyWeightsImported, 1);

      final csv = await backup2.exportBodyWeightsCsv();
      expect(csv.startsWith('\uFEFF'), true);
      expect(csv, contains('Дата;Вес (кг);Заметка;Обновлено'));
      expect(csv, contains('20.12.2026;81,5;'));
    } finally {
      await db2.close();
    }
  });
}
