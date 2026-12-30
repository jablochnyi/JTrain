import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/security/backup_crypto.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/stats_calculator.dart';

class BackupImportReport {
  const BackupImportReport({
    required this.sessionsImported,
    required this.plansImported,
    required this.exercisesImported,
    required this.bodyWeightsImported,
  });

  final int sessionsImported;
  final int plansImported;
  final int exercisesImported;
  final int bodyWeightsImported;
}

class BackupService {
  BackupService(this.db);

  final AppDatabase db;

  Future<String> exportJson({String? password}) async {
    final payload = await _buildRawDump();
    final envelope = await BackupCrypto.wrapPayload(
      payload: payload,
      schemaVersion: currentSchemaVersion,
      password: password,
    );
    return const JsonEncoder.withIndent('  ').convert(envelope);
  }

  bool isJsonBackupEncrypted(String jsonContent) {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map<String, dynamic>) return false;
    return BackupCrypto.isEncryptedEnvelope(decoded);
  }

  Future<BackupImportReport> importJson({
    required String jsonContent,
    String? password,
    required ImportStrategy strategy,
  }) async {
    final decoded = jsonDecode(jsonContent);
    if (decoded is! Map<String, dynamic>) {
      throw const BackupCryptoException('Файл не является корректным JSON.');
    }
    final schemaVersion = decoded['schema_version'];
    if (schemaVersion is! int || schemaVersion > currentSchemaVersion) {
      throw BackupCryptoException(
        'Неподдерживаемая версия схемы БД: $schemaVersion',
      );
    }

    final payload = await BackupCrypto.unwrapPayload(
      envelope: decoded,
      password: password,
    );

    return _applyDump(payload, strategy);
  }

  Future<Map<String, dynamic>> _buildRawDump() async {
    final mg = await db.select(db.muscleGroups).get();
    final ex = await db.select(db.exercises).get();
    final plans = await db.select(db.workoutPlans).get();
    final planItems = await db.select(db.workoutPlanItems).get();
    final schedules = await db.select(db.workoutSchedules).get();
    final exceptions = await db.select(db.scheduleExceptions).get();
    final sessions = await db.select(db.workoutSessions).get();
    final sesEx = await db.select(db.sessionExercises).get();
    final sets = await db.select(db.setEntries).get();
    final weights = await db.select(db.bodyWeights).get();
    final settings = await db.select(db.appSettings).get();

    return {
      'muscle_groups': mg.map((e) => e.toJson()).toList(),
      'exercises': ex.map((e) => e.toJson()).toList(),
      'workout_plans': plans.map((e) => e.toJson()).toList(),
      'workout_plan_items': planItems.map((e) => e.toJson()).toList(),
      'workout_schedules': schedules.map((e) => e.toJson()).toList(),
      'schedule_exceptions': exceptions.map((e) => e.toJson()).toList(),
      'workout_sessions': sessions.map((e) => e.toJson()).toList(),
      'session_exercises': sesEx.map((e) => e.toJson()).toList(),
      'set_entries': sets.map((e) => e.toJson()).toList(),
      'body_weights': weights.map((e) => e.toJson()).toList(),
      'app_settings': settings.map((e) => e.toJson()).toList(),
    };
  }

  Future<BackupImportReport> _applyDump(
    Map<String, dynamic> data,
    ImportStrategy strategy,
  ) async {
    List<Map<String, dynamic>> listOf(String key) {
      final raw = data[key];
      if (raw is! List) return const [];
      return raw.whereType<Map<String, dynamic>>().toList();
    }

    var exercisesCount = 0;
    var plansCount = 0;
    var sessionsCount = 0;
    var weightsCount = 0;

    await db.transaction(() async {
      await db.customStatement('PRAGMA foreign_keys = OFF;');
      try {
        if (strategy == ImportStrategy.replaceAll) {
          await db.delete(db.setEntries).go();
          await db.delete(db.sessionExercises).go();
          await db.delete(db.workoutSessions).go();
          await db.delete(db.scheduleExceptions).go();
          await db.delete(db.workoutSchedules).go();
          await db.delete(db.workoutPlanItems).go();
          await db.delete(db.workoutPlans).go();
          await db.delete(db.exercises).go();
          await db.delete(db.muscleGroups).go();
          await db.delete(db.bodyWeights).go();
          await db.delete(db.appSettings).go();
        }

        // Merge helper: skip if existing row has >= updatedAtUtc.
        Future<bool> shouldWrite(
          TableInfo table,
          GeneratedColumn<String> idCol,
          GeneratedColumn<int> updatedCol,
          String id,
          int incomingUpdated,
        ) async {
          if (strategy == ImportStrategy.replaceAll) return true;
          final existing = await (db.select(table)
                ..where((_) => idCol.equals(id)))
              .getSingleOrNull();
          if (existing == null) return true;
          final existingJson = existing.toJson();
          final currentUpdated =
              (existingJson[updatedCol.name] as num?)?.toInt() ??
                  (existingJson['updatedAtUtc'] as num?)?.toInt() ??
                  0;
          return incomingUpdated > currentUpdated;
        }

        for (final row in listOf('muscle_groups')) {
          final item = MuscleGroup.fromJson(row);
          if (await shouldWrite(
            db.muscleGroups,
            db.muscleGroups.id,
            db.muscleGroups.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.muscleGroups).insertOnConflictUpdate(item);
          }
        }

        for (final row in listOf('exercises')) {
          final item = Exercise.fromJson(row);
          if (await shouldWrite(
            db.exercises,
            db.exercises.id,
            db.exercises.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.exercises).insertOnConflictUpdate(item);
            exercisesCount++;
          }
        }

        for (final row in listOf('workout_plans')) {
          final item = WorkoutPlan.fromJson(row);
          if (await shouldWrite(
            db.workoutPlans,
            db.workoutPlans.id,
            db.workoutPlans.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.workoutPlans).insertOnConflictUpdate(item);
            plansCount++;
          }
        }

        for (final row in listOf('workout_plan_items')) {
          final item = WorkoutPlanItem.fromJson(row);
          if (await shouldWrite(
            db.workoutPlanItems,
            db.workoutPlanItems.id,
            db.workoutPlanItems.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.workoutPlanItems).insertOnConflictUpdate(item);
          }
        }

        for (final row in listOf('workout_schedules')) {
          final item = WorkoutSchedule.fromJson(row);
          if (await shouldWrite(
            db.workoutSchedules,
            db.workoutSchedules.id,
            db.workoutSchedules.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.workoutSchedules).insertOnConflictUpdate(item);
          }
        }

        for (final row in listOf('schedule_exceptions')) {
          final item = ScheduleException.fromJson(row);
          if (await shouldWrite(
            db.scheduleExceptions,
            db.scheduleExceptions.id,
            db.scheduleExceptions.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.scheduleExceptions).insertOnConflictUpdate(item);
          }
        }

        for (final row in listOf('workout_sessions')) {
          final item = WorkoutSession.fromJson(row);
          if (await shouldWrite(
            db.workoutSessions,
            db.workoutSessions.id,
            db.workoutSessions.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.workoutSessions).insertOnConflictUpdate(item);
            sessionsCount++;
          }
        }

        for (final row in listOf('session_exercises')) {
          final item = SessionExercise.fromJson(row);
          if (await shouldWrite(
            db.sessionExercises,
            db.sessionExercises.id,
            db.sessionExercises.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.sessionExercises).insertOnConflictUpdate(item);
          }
        }

        for (final row in listOf('set_entries')) {
          final item = SetEntry.fromJson(row);
          if (await shouldWrite(
            db.setEntries,
            db.setEntries.id,
            db.setEntries.updatedAtUtc,
            item.id,
            item.updatedAtUtc,
          )) {
            await db.into(db.setEntries).insertOnConflictUpdate(item);
          }
        }

        for (final row in listOf('body_weights')) {
          final item = BodyWeight.fromJson(row);
          if (strategy == ImportStrategy.replaceAll) {
            await db.into(db.bodyWeights).insertOnConflictUpdate(item);
            weightsCount++;
            continue;
          }
          final byDate = await (db.select(db.bodyWeights)
                ..where((t) => t.measuredDate.equals(item.measuredDate)))
              .getSingleOrNull();
          if (byDate == null) {
            final byId = await (db.select(db.bodyWeights)
                  ..where((t) => t.id.equals(item.id)))
                .getSingleOrNull();
            if (byId == null || item.updatedAtUtc > byId.updatedAtUtc) {
              await db.into(db.bodyWeights).insertOnConflictUpdate(item);
              weightsCount++;
            }
          } else if (item.updatedAtUtc > byDate.updatedAtUtc) {
            await (db.update(db.bodyWeights)
                  ..where((t) => t.id.equals(byDate.id)))
                .write(
              BodyWeightsCompanion(
                weightKg: Value(item.weightKg),
                note: Value(item.note),
                updatedAtUtc: Value(item.updatedAtUtc),
              ),
            );
            weightsCount++;
          }
        }

        for (final row in listOf('app_settings')) {
          final item = AppSetting.fromJson(row);
          if (await shouldWrite(
            db.appSettings,
            db.appSettings.key,
            db.appSettings.updatedAtUtc,
            item.key,
            item.updatedAtUtc,
          )) {
            await db.into(db.appSettings).insertOnConflictUpdate(item);
          }
        }
      } finally {
        await db.customStatement('PRAGMA foreign_keys = ON;');
      }
    });

    return BackupImportReport(
      sessionsImported: sessionsCount,
      plansImported: plansCount,
      exercisesImported: exercisesCount,
      bodyWeightsImported: weightsCount,
    );
  }

  static final Csv _excelCsv = Csv(
    fieldDelimiter: ';',
    lineDelimiter: '\r\n',
    addBom: true,
  );

  String _fmtDecimalRu(double? value, {int maxDecimals = 1}) {
    if (value == null) return '';
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(maxDecimals).replaceAll('.', ',');
  }

  String _fmtDurationMinutes(WorkoutSession s) {
    if (SessionStatus.fromDb(s.status) == SessionStatus.cancelled ||
        s.endedAtUtc == null) {
      return '';
    }
    final sec = (s.endedAtUtc! - s.startedAtUtc) ~/ 1000;
    if (sec < 0) return '';
    return _fmtDecimalRu(sec / 60.0);
  }

  Future<String> exportWorkoutsCsv() async {
    final sessions = await (db.select(db.workoutSessions)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtc)]))
        .get();
    final exercises = await (db.select(db.sessionExercises)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final sets = await (db.select(db.setEntries)
          ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
        .get();

    final exBySession = <String, List<SessionExercise>>{};
    for (final e in exercises) {
      (exBySession[e.sessionId] ??= []).add(e);
    }
    final setsByEx = <String, List<SetEntry>>{};
    for (final s in sets) {
      (setsByEx[s.sessionExerciseId] ??= []).add(s);
    }

    final rows = <List<dynamic>>[
      [
        'Дата',
        'План',
        'Группа мышц',
        'Статус',
        'Начало',
        'Окончание',
        'Длительность (мин)',
        'Упражнение',
        'Тип',
        'Подход',
        'Вес (кг)',
        'Повторения',
        'Время (сек)',
        'Выполнен',
        'Объём подхода (кг)',
      ],
    ];

    for (final s in sessions) {
      final status = SessionStatus.fromDb(s.status);
      final dateText = formatDisplayDate(s.localDate);
      final startText = formatTimeFromUtcMs(s.startedAtUtc);
      final endText =
          s.endedAtUtc == null ? '' : formatTimeFromUtcMs(s.endedAtUtc!);
      final durationMin = _fmtDurationMinutes(s);
      final exList = exBySession[s.id] ?? const [];

      if (exList.isEmpty) {
        rows.add([
          dateText,
          s.planNameSnapshot,
          s.muscleGroupSnapshot,
          status.labelRu,
          startText,
          endText,
          durationMin,
          '',
          '',
          '',
          '',
          '',
          '',
          '',
          '',
        ]);
      }
      for (final ex in exList) {
        final tracking = TrackingType.fromDb(ex.trackingTypeSnapshot);
        final setList = setsByEx[ex.id] ?? const [];
        for (final st in setList) {
          final tonnage = tracking == TrackingType.weightReps && st.isCompleted
              ? StatsCalculator.setTonnageKg(
                  trackingTypeSnapshot: tracking,
                  set: CalcSet(
                    isCompleted: st.isCompleted,
                    reps: st.reps,
                    weightKg: st.weightKg,
                    durationSec: st.durationSec,
                  ),
                )
              : null;
          rows.add([
            dateText,
            s.planNameSnapshot,
            s.muscleGroupSnapshot,
            status.labelRu,
            startText,
            endText,
            durationMin,
            ex.exerciseNameSnapshot,
            tracking.labelRu,
            st.setNumber,
            _fmtDecimalRu(st.weightKg),
            st.reps ?? '',
            st.durationSec ?? '',
            st.isCompleted ? 'Да' : 'Нет',
            tonnage == null || tonnage == 0 ? '' : _fmtDecimalRu(tonnage),
          ]);
        }
      }
    }

    return _excelCsv.encode(rows);
  }

  Future<String> exportBodyWeightsCsv() async {
    final weights = await (db.select(db.bodyWeights)
          ..orderBy([(t) => OrderingTerm.desc(t.measuredDate)]))
        .get();
    final rows = <List<dynamic>>[
      ['Дата', 'Вес (кг)', 'Заметка', 'Обновлено'],
      for (final w in weights)
        [
          formatDisplayDate(w.measuredDate),
          _fmtDecimalRu(w.weightKg),
          w.note,
          formatDateTimeFromUtcMs(w.updatedAtUtc),
        ],
    ];
    return _excelCsv.encode(rows);
  }
}
