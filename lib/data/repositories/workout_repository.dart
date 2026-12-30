import 'package:drift/drift.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/uuid_util.dart';
import '../../domain/schedule_resolver.dart';
import '../../domain/stats_calculator.dart';

class PlanItemWithExercise {
  const PlanItemWithExercise({required this.item, required this.exercise});
  final WorkoutPlanItem item;
  final Exercise exercise;
}

class PlanWithDetails {
  const PlanWithDetails({
    required this.plan,
    required this.muscleGroup,
    required this.items,
    required this.schedules,
  });

  final WorkoutPlan plan;
  final MuscleGroup muscleGroup;
  final List<PlanItemWithExercise> items;
  final List<WorkoutSchedule> schedules;
}

class SessionExerciseWithSets {
  const SessionExerciseWithSets({
    required this.exercise,
    required this.sets,
  });

  final SessionExercise exercise;
  final List<SetEntry> sets;
}

class SessionWithDetails {
  const SessionWithDetails({
    required this.session,
    required this.exercises,
  });

  final WorkoutSession session;
  final List<SessionExerciseWithSets> exercises;

  CalcSession toCalcSession() => CalcSession(
        id: session.id,
        sourcePlanId: session.sourcePlanId,
        planNameSnapshot: session.planNameSnapshot,
        muscleGroupSnapshot: session.muscleGroupSnapshot,
        localDate: session.localDate,
        startedAtUtc: session.startedAtUtc,
        endedAtUtc: session.endedAtUtc,
        status: SessionStatus.fromDb(session.status),
        exercises: exercises
            .map(
              (e) => CalcExercise(
                exerciseId: e.exercise.exerciseId,
                exerciseNameSnapshot: e.exercise.exerciseNameSnapshot,
                trackingTypeSnapshot:
                    TrackingType.fromDb(e.exercise.trackingTypeSnapshot),
                loadModeSnapshot: LoadMode.fromDb(e.exercise.loadModeSnapshot),
                sets: e.sets
                    .map(
                      (s) => CalcSet(
                        isCompleted: s.isCompleted,
                        reps: s.reps,
                        weightKg: s.weightKg,
                        durationSec: s.durationSec,
                      ),
                    )
                    .toList(),
              ),
            )
            .toList(),
      );
}

class PreviousSetHint {
  const PreviousSetHint({this.reps, this.weightKg, this.durationSec});
  final int? reps;
  final double? weightKg;
  final int? durationSec;
}

class PreviousExerciseResult {
  const PreviousExerciseResult({
    required this.sessionId,
    required this.localDate,
    required this.trackingType,
    required this.sets,
  });

  final String sessionId;
  final String localDate;
  final TrackingType trackingType;
  final List<PreviousSetHint> sets;

  String get compactText => formatSetsCompact(
        trackingType,
        sets
            .map(
              (s) => CalcSet(
                isCompleted: true,
                reps: s.reps,
                weightKg: s.weightKg,
                durationSec: s.durationSec,
              ),
            )
            .toList(),
      );
}

class DomainSettings {
  const DomainSettings({
    required this.forgottenSessionThresholdHours,
  });

  final int forgottenSessionThresholdHours;
}

class PlanItemDraft {
  const PlanItemDraft({
    required this.exerciseId,
    required this.targetSets,
    required this.targetRepsOrSec,
  });

  final String exerciseId;
  final int targetSets;
  final int targetRepsOrSec;
}

class WorkoutRepository {
  WorkoutRepository(this.db);

  final AppDatabase db;

  // ---------------- Settings ----------------

  Stream<DomainSettings> watchDomainSettings() {
    return db.select(db.appSettings).watch().map(_parseDomainSettings);
  }

  Future<DomainSettings> getDomainSettings() async {
    final rows = await db.select(db.appSettings).get();
    return _parseDomainSettings(rows);
  }

  DomainSettings _parseDomainSettings(List<AppSetting> rows) {
    final map = {for (final r in rows) r.key: r.value};
    final threshold =
        int.tryParse(map[AppSettingKeys.forgottenSessionThresholdHours] ?? '') ??
            12;
    return DomainSettings(
      forgottenSessionThresholdHours: threshold.clamp(1, 72),
    );
  }

  Future<void> setForgottenSessionThresholdHours(int hours) async {
    await _setSetting(
      AppSettingKeys.forgottenSessionThresholdHours,
      hours.clamp(1, 72).toString(),
    );
  }

  Future<void> _setSetting(String key, String value) async {
    await db.into(db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: value,
            updatedAtUtc: nowUtcMs(),
          ),
        );
  }

  // ---------------- Muscle Groups ----------------

  Stream<List<MuscleGroup>> watchMuscleGroups() {
    return (db.select(db.muscleGroups)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Future<List<MuscleGroup>> getMuscleGroups() {
    return (db.select(db.muscleGroups)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  // ---------------- Exercises ----------------

  Stream<List<Exercise>> watchExercises({bool includeArchived = false}) {
    final q = db.select(db.exercises);
    if (!includeArchived) {
      q.where((t) => t.isArchived.equals(false));
    }
    q.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return q.watch();
  }

  Future<String> createExercise({
    required String name,
    required String muscleGroupId,
    required TrackingType trackingType,
    required LoadMode loadMode,
  }) async {
    final id = newUuid();
    final now = nowUtcMs();
    await db.into(db.exercises).insert(
          ExercisesCompanion.insert(
            id: id,
            name: name.trim(),
            defaultMuscleGroupId: muscleGroupId,
            trackingType: trackingType.dbValue,
            loadMode: Value(
              trackingType == TrackingType.weightReps
                  ? loadMode.dbValue
                  : LoadMode.single.dbValue,
            ),
            isBuiltin: const Value(false),
            isArchived: const Value(false),
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );
    return id;
  }

  Future<void> updateExercise({
    required String id,
    required String name,
    required String muscleGroupId,
    required TrackingType trackingType,
    required LoadMode loadMode,
  }) async {
    await (db.update(db.exercises)..where((t) => t.id.equals(id))).write(
      ExercisesCompanion(
        name: Value(name.trim()),
        defaultMuscleGroupId: Value(muscleGroupId),
        trackingType: Value(trackingType.dbValue),
        loadMode: Value(
          trackingType == TrackingType.weightReps
              ? loadMode.dbValue
              : LoadMode.single.dbValue,
        ),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  Future<void> setExerciseArchived(String id, bool archived) async {
    await (db.update(db.exercises)..where((t) => t.id.equals(id))).write(
      ExercisesCompanion(
        isArchived: Value(archived),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  // ---------------- Plans & Schedules ----------------

  Stream<List<PlanWithDetails>> watchPlans({bool includeArchived = false}) {
    final plansStream = (db.select(db.workoutPlans)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
    return plansStream.asyncMap((plans) async {
      final filtered = includeArchived
          ? plans
          : plans.where((p) => !p.isArchived).toList();
      final groups = await getMuscleGroups();
      final groupMap = {for (final g in groups) g.id: g};
      final allEx = await db.select(db.exercises).get();
      final exMap = {for (final e in allEx) e.id: e};
      final allItems = await (db.select(db.workoutPlanItems)
            ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
          .get();
      final allSchedules = await db.select(db.workoutSchedules).get();

      return filtered.map((plan) {
        final items = allItems
            .where((i) => i.planId == plan.id && exMap.containsKey(i.exerciseId))
            .map((i) => PlanItemWithExercise(item: i, exercise: exMap[i.exerciseId]!))
            .toList();
        final schedules =
            allSchedules.where((s) => s.planId == plan.id).toList();
        return PlanWithDetails(
          plan: plan,
          muscleGroup: groupMap[plan.primaryMuscleGroupId] ??
              groups.first,
          items: items,
          schedules: schedules,
        );
      }).toList();
    });
  }

  Future<PlanWithDetails?> getPlanDetails(String planId) async {
    final plan = await (db.select(db.workoutPlans)
          ..where((t) => t.id.equals(planId)))
        .getSingleOrNull();
    if (plan == null) return null;
    final group = await (db.select(db.muscleGroups)
          ..where((t) => t.id.equals(plan.primaryMuscleGroupId)))
        .getSingle();
    final items = await (db.select(db.workoutPlanItems)
          ..where((t) => t.planId.equals(planId))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final allEx = await db.select(db.exercises).get();
    final exMap = {for (final e in allEx) e.id: e};
    final schedules = await (db.select(db.workoutSchedules)
          ..where((t) => t.planId.equals(planId)))
        .get();
    return PlanWithDetails(
      plan: plan,
      muscleGroup: group,
      items: items
          .where((i) => exMap.containsKey(i.exerciseId))
          .map((i) => PlanItemWithExercise(item: i, exercise: exMap[i.exerciseId]!))
          .toList(),
      schedules: schedules,
    );
  }

  Future<String> savePlan({
    String? existingId,
    required String name,
    required String primaryMuscleGroupId,
    required List<PlanItemDraft> items,
  }) async {
    final now = nowUtcMs();
    final planId = existingId ?? newUuid();
    await db.transaction(() async {
      if (existingId == null) {
        await db.into(db.workoutPlans).insert(
              WorkoutPlansCompanion.insert(
                id: planId,
                name: name.trim(),
                primaryMuscleGroupId: primaryMuscleGroupId,
                isArchived: const Value(false),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );
      } else {
        await (db.update(db.workoutPlans)
              ..where((t) => t.id.equals(planId)))
            .write(
          WorkoutPlansCompanion(
            name: Value(name.trim()),
            primaryMuscleGroupId: Value(primaryMuscleGroupId),
            updatedAtUtc: Value(now),
          ),
        );
        await (db.delete(db.workoutPlanItems)
              ..where((t) => t.planId.equals(planId)))
            .go();
      }
      for (var i = 0; i < items.length; i++) {
        final d = items[i];
        await db.into(db.workoutPlanItems).insert(
              WorkoutPlanItemsCompanion.insert(
                id: newUuid(),
                planId: planId,
                exerciseId: d.exerciseId,
                sortOrder: i,
                targetSets: Value(d.targetSets.clamp(1, 30)),
                targetRepsOrSec: Value(d.targetRepsOrSec.clamp(1, 3600)),
                updatedAtUtc: now,
              ),
            );
      }
    });
    return planId;
  }

  Future<String> duplicatePlan(String planId) async {
    final details = await getPlanDetails(planId);
    if (details == null) {
      throw StateError('Plan not found: $planId');
    }
    return savePlan(
      name: '${details.plan.name} (копия)',
      primaryMuscleGroupId: details.plan.primaryMuscleGroupId,
      items: details.items
          .map(
            (e) => PlanItemDraft(
              exerciseId: e.exercise.id,
              targetSets: e.item.targetSets,
              targetRepsOrSec: e.item.targetRepsOrSec,
            ),
          )
          .toList(),
    );
  }

  Future<void> setPlanArchived(String planId, bool archived) async {
    await (db.update(db.workoutPlans)..where((t) => t.id.equals(planId))).write(
      WorkoutPlansCompanion(
        isArchived: Value(archived),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  Future<List<ResolvedScheduleOccurrence>> getScheduleOccurrences(
    String rangeStart,
    String rangeEnd,
  ) async {
    final schedules = await (db.select(db.workoutSchedules)
          ..where((t) => t.isActive.equals(true)))
        .get();
    final exceptions = await db.select(db.scheduleExceptions).get();
    return ScheduleResolver.resolveForRange(
      schedules: schedules
          .map(
            (s) => ScheduleRule(
              id: s.id,
              planId: s.planId,
              scheduleType: ScheduleType.fromDb(s.scheduleType),
              isActive: s.isActive,
              scheduledDate: s.scheduledDate,
              weekdayMask: s.weekdayMask,
              startDate: s.startDate,
              endDate: s.endDate,
            ),
          )
          .toList(),
      exceptions: exceptions
          .map(
            (e) => ScheduleExceptionRule(
              scheduleId: e.scheduleId,
              exceptionDate: e.exceptionDate,
              action: ExceptionAction.fromDb(e.action),
              newDate: e.newDate,
            ),
          )
          .toList(),
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
  }

  Future<String> addOneOffSchedule({
    required String planId,
    required String scheduledDate,
  }) async {
    final id = newUuid();
    await db.into(db.workoutSchedules).insert(
          WorkoutSchedulesCompanion.insert(
            id: id,
            planId: planId,
            scheduleType: ScheduleType.oneOff.dbValue,
            scheduledDate: Value(scheduledDate),
            isActive: const Value(true),
            updatedAtUtc: nowUtcMs(),
          ),
        );
    return id;
  }

  Future<String> addWeeklySchedule({
    required String planId,
    required int weekdayMask,
    required String startDate,
    String? endDate,
  }) async {
    final id = newUuid();
    await db.into(db.workoutSchedules).insert(
          WorkoutSchedulesCompanion.insert(
            id: id,
            planId: planId,
            scheduleType: ScheduleType.weekly.dbValue,
            weekdayMask: Value(weekdayMask),
            startDate: Value(startDate),
            endDate: Value(endDate),
            isActive: const Value(true),
            updatedAtUtc: nowUtcMs(),
          ),
        );
    return id;
  }

  Future<void> deleteSchedule(String scheduleId) async {
    await (db.delete(db.workoutSchedules)
          ..where((t) => t.id.equals(scheduleId)))
        .go();
  }

  Future<void> addScheduleException({
    required String scheduleId,
    required String exceptionDate,
    required ExceptionAction action,
    String? newDate,
  }) async {
    if (action == ExceptionAction.rescheduled &&
        (newDate == null || newDate.isEmpty)) {
      throw ArgumentError('newDate is required when action is rescheduled');
    }
    await db.into(db.scheduleExceptions).insert(
          ScheduleExceptionsCompanion.insert(
            id: newUuid(),
            scheduleId: scheduleId,
            exceptionDate: exceptionDate,
            action: action.dbValue,
            newDate: Value(action == ExceptionAction.rescheduled ? newDate : null),
            updatedAtUtc: nowUtcMs(),
          ),
        );
  }

  // ---------------- Active Session & History ----------------

  Stream<WorkoutSession?> watchActiveSession() {
    return (db.select(db.workoutSessions)
          ..where((t) => t.status.equals(SessionStatus.inProgress.dbValue))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtc)])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<String> startSessionFromPlan({
    required String planId,
    String? scheduleId,
    String? localDateOverride,
  }) async {
    final details = await getPlanDetails(planId);
    if (details == null) {
      throw StateError('Plan not found: $planId');
    }

    final existingActive = await (db.select(db.workoutSessions)
          ..where((t) => t.status.equals(SessionStatus.inProgress.dbValue))
          ..limit(1))
        .getSingleOrNull();
    if (existingActive != null) {
      return existingActive.id;
    }

    final nowDt = DateTime.now();
    final nowMs = nowDt.toUtc().millisecondsSinceEpoch;
    final sessionId = newUuid();
    final groups = await getMuscleGroups();
    final groupMap = {for (final g in groups) g.id: g.name};

    await db.transaction(() async {
      await db.into(db.workoutSessions).insert(
            WorkoutSessionsCompanion.insert(
              id: sessionId,
              sourcePlanId: Value(planId),
              scheduleId: Value(scheduleId),
              planNameSnapshot: details.plan.name,
              muscleGroupSnapshot: details.muscleGroup.name,
              localDate: localDateOverride ?? formatLocalDate(nowDt),
              utcOffsetMinutesAtStart: nowDt.timeZoneOffset.inMinutes,
              startedAtUtc: nowMs,
              status: SessionStatus.inProgress.dbValue,
              updatedAtUtc: nowMs,
            ),
          );

      for (var i = 0; i < details.items.length; i++) {
        final item = details.items[i];
        final seId = newUuid();
        await db.into(db.sessionExercises).insert(
              SessionExercisesCompanion.insert(
                id: seId,
                sessionId: sessionId,
                exerciseId: Value(item.exercise.id),
                exerciseNameSnapshot: item.exercise.name,
                muscleGroupSnapshot:
                    groupMap[item.exercise.defaultMuscleGroupId] ??
                        details.muscleGroup.name,
                trackingTypeSnapshot: item.exercise.trackingType,
                loadModeSnapshot: item.exercise.loadMode,
                sortOrder: i,
                updatedAtUtc: nowMs,
              ),
            );

        final prevHints = await getPreviousSessionSetsForExercise(
          exerciseId: item.exercise.id,
          excludeSessionId: sessionId,
        );
        final tracking = TrackingType.fromDb(item.exercise.trackingType);
        final count = item.item.targetSets.clamp(1, 20);
        for (var s = 0; s < count; s++) {
          final hint = s < prevHints.length
              ? prevHints[s]
              : (prevHints.isNotEmpty ? prevHints.last : null);
          await db.into(db.setEntries).insert(
                SetEntriesCompanion.insert(
                  id: newUuid(),
                  sessionExerciseId: seId,
                  setNumber: s + 1,
                  reps: Value(
                    tracking == TrackingType.duration
                        ? null
                        : (hint?.reps ?? item.item.targetRepsOrSec),
                  ),
                  weightKg: Value(
                    tracking == TrackingType.weightReps ? hint?.weightKg : null,
                  ),
                  durationSec: Value(
                    tracking == TrackingType.duration
                        ? (hint?.durationSec ?? item.item.targetRepsOrSec)
                        : null,
                  ),
                  isCompleted: const Value(false),
                  updatedAtUtc: nowMs,
                ),
              );
        }
      }
    });
    return sessionId;
  }

  Future<String> startEmptySession({String name = 'Свободная тренировка'}) async {
    final existingActive = await (db.select(db.workoutSessions)
          ..where((t) => t.status.equals(SessionStatus.inProgress.dbValue))
          ..limit(1))
        .getSingleOrNull();
    if (existingActive != null) {
      return existingActive.id;
    }

    final nowDt = DateTime.now();
    final nowMs = nowDt.toUtc().millisecondsSinceEpoch;
    final sessionId = newUuid();
    await db.into(db.workoutSessions).insert(
          WorkoutSessionsCompanion.insert(
            id: sessionId,
            planNameSnapshot: name,
            muscleGroupSnapshot: 'Смешанная',
            localDate: formatLocalDate(nowDt),
            utcOffsetMinutesAtStart: nowDt.timeZoneOffset.inMinutes,
            startedAtUtc: nowMs,
            status: SessionStatus.inProgress.dbValue,
            updatedAtUtc: nowMs,
          ),
        );
    return sessionId;
  }

  Future<String> repeatSession(String sourceSessionId) async {
    final existingActive = await (db.select(db.workoutSessions)
          ..where((t) => t.status.equals(SessionStatus.inProgress.dbValue))
          ..limit(1))
        .getSingleOrNull();
    if (existingActive != null) {
      return existingActive.id;
    }

    final source = await getSessionDetails(sourceSessionId);
    if (source == null) {
      throw StateError('Session not found: $sourceSessionId');
    }

    final nowDt = DateTime.now();
    final nowMs = nowDt.toUtc().millisecondsSinceEpoch;
    final sessionId = newUuid();

    await db.transaction(() async {
      await db.into(db.workoutSessions).insert(
            WorkoutSessionsCompanion.insert(
              id: sessionId,
              sourcePlanId: Value(source.session.sourcePlanId),
              planNameSnapshot: source.session.planNameSnapshot,
              muscleGroupSnapshot: source.session.muscleGroupSnapshot,
              localDate: formatLocalDate(nowDt),
              utcOffsetMinutesAtStart: nowDt.timeZoneOffset.inMinutes,
              startedAtUtc: nowMs,
              status: SessionStatus.inProgress.dbValue,
              updatedAtUtc: nowMs,
            ),
          );

      for (var i = 0; i < source.exercises.length; i++) {
        final srcEx = source.exercises[i];
        final seId = newUuid();
        await db.into(db.sessionExercises).insert(
              SessionExercisesCompanion.insert(
                id: seId,
                sessionId: sessionId,
                exerciseId: Value(srcEx.exercise.exerciseId),
                exerciseNameSnapshot: srcEx.exercise.exerciseNameSnapshot,
                muscleGroupSnapshot: srcEx.exercise.muscleGroupSnapshot,
                trackingTypeSnapshot: srcEx.exercise.trackingTypeSnapshot,
                loadModeSnapshot: srcEx.exercise.loadModeSnapshot,
                sortOrder: i,
                updatedAtUtc: nowMs,
              ),
            );
        for (var s = 0; s < srcEx.sets.length; s++) {
          final srcSet = srcEx.sets[s];
          await db.into(db.setEntries).insert(
                SetEntriesCompanion.insert(
                  id: newUuid(),
                  sessionExerciseId: seId,
                  setNumber: s + 1,
                  reps: Value(srcSet.reps),
                  weightKg: Value(srcSet.weightKg),
                  durationSec: Value(srcSet.durationSec),
                  isCompleted: const Value(false),
                  updatedAtUtc: nowMs,
                ),
              );
        }
      }
    });
    return sessionId;
  }

  Future<PreviousExerciseResult?> getPreviousExerciseResult({
    required String exerciseId,
    String? excludeSessionId,
  }) async {
    final completedSessions = await (db.select(db.workoutSessions)
          ..where((t) => t.status.equals(SessionStatus.completed.dbValue))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtc)]))
        .get();
    for (final s in completedSessions) {
      if (s.id == excludeSessionId) continue;
      final se = await (db.select(db.sessionExercises)
            ..where(
              (t) =>
                  t.sessionId.equals(s.id) &
                  t.exerciseId.equals(exerciseId),
            )
            ..limit(1))
          .getSingleOrNull();
      if (se == null) continue;
      final sets = await (db.select(db.setEntries)
            ..where(
              (t) =>
                  t.sessionExerciseId.equals(se.id) &
                  t.isCompleted.equals(true),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
          .get();
      if (sets.isNotEmpty) {
        return PreviousExerciseResult(
          sessionId: s.id,
          localDate: s.localDate,
          trackingType: TrackingType.fromDb(se.trackingTypeSnapshot),
          sets: sets
              .map(
                (st) => PreviousSetHint(
                  reps: st.reps,
                  weightKg: st.weightKg,
                  durationSec: st.durationSec,
                ),
              )
              .toList(),
        );
      }
    }
    return null;
  }

  Future<List<PreviousSetHint>> getPreviousSessionSetsForExercise({
    required String exerciseId,
    String? excludeSessionId,
  }) async {
    final res = await getPreviousExerciseResult(
      exerciseId: exerciseId,
      excludeSessionId: excludeSessionId,
    );
    return res?.sets ?? const [];
  }

  Stream<SessionWithDetails?> watchSessionDetails(String sessionId) {
    final trigger = db.select(db.workoutSessions)
      ..where((t) => t.id.equals(sessionId));
    return trigger.watchSingleOrNull().asyncMap((session) async {
      if (session == null) return null;
      return _loadSessionDetails(session);
    });
  }

  Future<SessionWithDetails?> getSessionDetails(String sessionId) async {
    final session = await (db.select(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .getSingleOrNull();
    if (session == null) return null;
    return _loadSessionDetails(session);
  }

  Future<SessionWithDetails> _loadSessionDetails(WorkoutSession session) async {
    final sesExercises = await (db.select(db.sessionExercises)
          ..where((t) => t.sessionId.equals(session.id))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final ids = sesExercises.map((e) => e.id).toList();
    final sets = ids.isEmpty
        ? <SetEntry>[]
        : await (db.select(db.setEntries)
              ..where((t) => t.sessionExerciseId.isIn(ids))
              ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
            .get();
    final setsByEx = <String, List<SetEntry>>{};
    for (final st in sets) {
      (setsByEx[st.sessionExerciseId] ??= []).add(st);
    }
    return SessionWithDetails(
      session: session,
      exercises: sesExercises
          .map(
            (e) => SessionExerciseWithSets(
              exercise: e,
              sets: setsByEx[e.id] ?? const [],
            ),
          )
          .toList(),
    );
  }

  Future<List<SessionWithDetails>> getAllSessionsWithDetails() async {
    final sessions = await (db.select(db.workoutSessions)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAtUtc)]))
        .get();
    if (sessions.isEmpty) return const [];
    final allEx = await (db.select(db.sessionExercises)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final allSets = await (db.select(db.setEntries)
          ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
        .get();
    final setsByEx = <String, List<SetEntry>>{};
    for (final st in allSets) {
      (setsByEx[st.sessionExerciseId] ??= []).add(st);
    }
    final exBySession = <String, List<SessionExerciseWithSets>>{};
    for (final ex in allEx) {
      (exBySession[ex.sessionId] ??= []).add(
        SessionExerciseWithSets(
          exercise: ex,
          sets: setsByEx[ex.id] ?? const [],
        ),
      );
    }
    return sessions
        .map(
          (s) => SessionWithDetails(
            session: s,
            exercises: exBySession[s.id] ?? const [],
          ),
        )
        .toList();
  }

  Future<void> addExerciseToSession(String sessionId, Exercise exercise) async {
    final now = nowUtcMs();
    final groups = await getMuscleGroups();
    final groupMap = {for (final g in groups) g.id: g.name};
    final existing = await (db.select(db.sessionExercises)
          ..where((t) => t.sessionId.equals(sessionId)))
        .get();
    final seId = newUuid();
    final prevHints = await getPreviousSessionSetsForExercise(
      exerciseId: exercise.id,
      excludeSessionId: sessionId,
    );
    final tracking = TrackingType.fromDb(exercise.trackingType);

    await db.transaction(() async {
      await db.into(db.sessionExercises).insert(
            SessionExercisesCompanion.insert(
              id: seId,
              sessionId: sessionId,
              exerciseId: Value(exercise.id),
              exerciseNameSnapshot: exercise.name,
              muscleGroupSnapshot:
                  groupMap[exercise.defaultMuscleGroupId] ?? 'Прочее',
              trackingTypeSnapshot: exercise.trackingType,
              loadModeSnapshot: exercise.loadMode,
              sortOrder: existing.length,
              updatedAtUtc: now,
            ),
          );
      final hint = prevHints.isNotEmpty ? prevHints.first : null;
      await db.into(db.setEntries).insert(
            SetEntriesCompanion.insert(
              id: newUuid(),
              sessionExerciseId: seId,
              setNumber: 1,
              reps: Value(
                tracking == TrackingType.duration ? null : (hint?.reps ?? 10),
              ),
              weightKg: Value(
                tracking == TrackingType.weightReps ? hint?.weightKg : null,
              ),
              durationSec: Value(
                tracking == TrackingType.duration
                    ? (hint?.durationSec ?? 45)
                    : null,
              ),
              isCompleted: const Value(false),
              updatedAtUtc: now,
            ),
          );
    });
  }

  Future<void> removeExerciseFromSession(String sessionExerciseId) async {
    await (db.delete(db.sessionExercises)
          ..where((t) => t.id.equals(sessionExerciseId)))
        .go();
  }

  Future<void> addSetEntry(
    String sessionExerciseId, {
    int? reps,
    double? weightKg,
    int? durationSec,
  }) async {
    final existing = await (db.select(db.setEntries)
          ..where((t) => t.sessionExerciseId.equals(sessionExerciseId))
          ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
        .get();
    final last = existing.isNotEmpty ? existing.last : null;
    await db.into(db.setEntries).insert(
          SetEntriesCompanion.insert(
            id: newUuid(),
            sessionExerciseId: sessionExerciseId,
            setNumber: existing.length + 1,
            reps: Value(reps ?? last?.reps),
            weightKg: Value(weightKg ?? last?.weightKg),
            durationSec: Value(durationSec ?? last?.durationSec),
            isCompleted: const Value(false),
            updatedAtUtc: nowUtcMs(),
          ),
        );
  }

  Future<void> updateSetEntry({
    required String setId,
    int? reps,
    double? weightKg,
    int? durationSec,
    bool? isCompleted,
    bool updateReps = false,
    bool updateWeight = false,
    bool updateDuration = false,
  }) async {
    await (db.update(db.setEntries)..where((t) => t.id.equals(setId))).write(
      SetEntriesCompanion(
        reps: updateReps ? Value(reps) : const Value.absent(),
        weightKg: updateWeight ? Value(weightKg) : const Value.absent(),
        durationSec: updateDuration ? Value(durationSec) : const Value.absent(),
        isCompleted:
            isCompleted != null ? Value(isCompleted) : const Value.absent(),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  Future<void> deleteSetEntry(String setId, String sessionExerciseId) async {
    await db.transaction(() async {
      await (db.delete(db.setEntries)..where((t) => t.id.equals(setId))).go();
      final remaining = await (db.select(db.setEntries)
            ..where((t) => t.sessionExerciseId.equals(sessionExerciseId))
            ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
          .get();
      for (var i = 0; i < remaining.length; i++) {
        if (remaining[i].setNumber != i + 1) {
          await (db.update(db.setEntries)
                ..where((t) => t.id.equals(remaining[i].id)))
              .write(
            SetEntriesCompanion(
              setNumber: Value(i + 1),
              updatedAtUtc: Value(nowUtcMs()),
            ),
          );
        }
      }
    });
  }

  Future<void> completeSession({
    required String sessionId,
    int? endedAtUtc,
    String? notes,
    bool saveChangesToPlan = false,
  }) async {
    final now = nowUtcMs();
    final session = await (db.select(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .getSingle();
    final endMs = endedAtUtc ?? now;
    if (endMs < session.startedAtUtc) {
      throw ArgumentError('Время окончания не может быть раньше начала.');
    }

    await db.transaction(() async {
      await (db.update(db.workoutSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(
        WorkoutSessionsCompanion(
          endedAtUtc: Value(endMs),
          status: Value(SessionStatus.completed.dbValue),
          notes: notes != null ? Value(notes) : const Value.absent(),
          updatedAtUtc: Value(now),
        ),
      );

      if (saveChangesToPlan && session.sourcePlanId != null) {
        final details = await _loadSessionDetails(session);
        await (db.delete(db.workoutPlanItems)
              ..where((t) => t.planId.equals(session.sourcePlanId!)))
            .go();
        var sortIdx = 0;
        for (final ex in details.exercises) {
          final exId = ex.exercise.exerciseId;
          if (exId == null) continue;
          final targetSets = ex.sets.isEmpty ? 3 : ex.sets.length;
          final tracking = TrackingType.fromDb(ex.exercise.trackingTypeSnapshot);
          final targetRepOrSec = ex.sets.isNotEmpty
              ? (tracking == TrackingType.duration
                  ? (ex.sets.first.durationSec ?? 45)
                  : (ex.sets.first.reps ?? 10))
              : (tracking == TrackingType.duration ? 45 : 10);
          await db.into(db.workoutPlanItems).insert(
                WorkoutPlanItemsCompanion.insert(
                  id: newUuid(),
                  planId: session.sourcePlanId!,
                  exerciseId: exId,
                  sortOrder: sortIdx++,
                  targetSets: Value(targetSets),
                  targetRepsOrSec: Value(targetRepOrSec),
                  updatedAtUtc: now,
                ),
              );
        }
        await (db.update(db.workoutPlans)
              ..where((t) => t.id.equals(session.sourcePlanId!)))
            .write(WorkoutPlansCompanion(updatedAtUtc: Value(now)));
      }
    });
  }

  Future<void> cancelSession(String sessionId) async {
    await (db.update(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(
      WorkoutSessionsCompanion(
        endedAtUtc: const Value(null),
        status: Value(SessionStatus.cancelled.dbValue),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  Future<void> updateSessionEndedAt({
    required String sessionId,
    required int endedAtUtc,
  }) async {
    final session = await (db.select(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .getSingle();
    if (endedAtUtc < session.startedAtUtc) {
      throw ArgumentError('Время окончания не может быть раньше начала.');
    }
    await (db.update(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(
      WorkoutSessionsCompanion(
        endedAtUtc: Value(endedAtUtc),
        status: Value(SessionStatus.completed.dbValue),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  Future<void> updateSessionNotes(String sessionId, String notes) async {
    await (db.update(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(
      WorkoutSessionsCompanion(
        notes: Value(notes),
        updatedAtUtc: Value(nowUtcMs()),
      ),
    );
  }

  Future<void> deleteSession(String sessionId) async {
    await (db.delete(db.workoutSessions)
          ..where((t) => t.id.equals(sessionId)))
        .go();
  }

  // ---------------- Body Weight ----------------

  Stream<List<BodyWeight>> watchBodyWeights() {
    return (db.select(db.bodyWeights)
          ..orderBy([(t) => OrderingTerm.desc(t.measuredDate)]))
        .watch();
  }

  Future<void> upsertBodyWeight({
    required String measuredDate,
    required double weightKg,
    String note = '',
  }) async {
    final existing = await (db.select(db.bodyWeights)
          ..where((t) => t.measuredDate.equals(measuredDate)))
        .getSingleOrNull();
    final now = nowUtcMs();
    if (existing != null) {
      await (db.update(db.bodyWeights)
            ..where((t) => t.id.equals(existing.id)))
          .write(
        BodyWeightsCompanion(
          weightKg: Value(weightKg),
          note: Value(note.trim()),
          updatedAtUtc: Value(now),
        ),
      );
    } else {
      await db.into(db.bodyWeights).insert(
            BodyWeightsCompanion.insert(
              id: newUuid(),
              measuredDate: measuredDate,
              weightKg: weightKg,
              note: Value(note.trim()),
              updatedAtUtc: now,
            ),
          );
    }
  }

  Future<void> deleteBodyWeight(String id) async {
    await (db.delete(db.bodyWeights)..where((t) => t.id.equals(id))).go();
  }
}
