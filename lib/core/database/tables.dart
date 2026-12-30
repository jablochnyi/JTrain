import 'package:drift/drift.dart';

class MuscleGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer()();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Exercises extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get defaultMuscleGroupId =>
      text().references(MuscleGroups, #id, onDelete: KeyAction.restrict)();
  TextColumn get trackingType => text()();
  TextColumn get loadMode => text().withDefault(const Constant('single'))();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get createdAtUtc => integer()();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class WorkoutPlans extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get primaryMuscleGroupId =>
      text().references(MuscleGroups, #id, onDelete: KeyAction.restrict)();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get createdAtUtc => integer()();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class WorkoutPlanItems extends Table {
  TextColumn get id => text()();
  TextColumn get planId =>
      text().references(WorkoutPlans, #id, onDelete: KeyAction.cascade)();
  TextColumn get exerciseId =>
      text().references(Exercises, #id, onDelete: KeyAction.restrict)();
  IntColumn get sortOrder => integer()();
  IntColumn get targetSets => integer().withDefault(const Constant(3))();
  IntColumn get targetRepsOrSec => integer().withDefault(const Constant(10))();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_schedules_plan_active', columns: {#planId, #isActive})
class WorkoutSchedules extends Table {
  TextColumn get id => text()();
  TextColumn get planId =>
      text().references(WorkoutPlans, #id, onDelete: KeyAction.cascade)();
  TextColumn get scheduleType => text()();
  TextColumn get scheduledDate => text().nullable()();
  IntColumn get weekdayMask => integer().nullable()();
  TextColumn get startDate => text().nullable()();
  TextColumn get endDate => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(
  name: 'idx_schedule_exceptions_lookup',
  columns: {#scheduleId, #exceptionDate},
)
class ScheduleExceptions extends Table {
  TextColumn get id => text()();
  TextColumn get scheduleId =>
      text().references(WorkoutSchedules, #id, onDelete: KeyAction.cascade)();
  TextColumn get exceptionDate => text()();
  TextColumn get action => text()();
  TextColumn get newDate => text().nullable()();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_sessions_local_date', columns: {#localDate})
@TableIndex(name: 'idx_sessions_source_plan', columns: {#sourcePlanId})
@TableIndex(name: 'idx_sessions_status', columns: {#status})
class WorkoutSessions extends Table {
  TextColumn get id => text()();
  TextColumn get sourcePlanId => text()
      .nullable()
      .references(WorkoutPlans, #id, onDelete: KeyAction.setNull)();
  TextColumn get scheduleId => text()
      .nullable()
      .references(WorkoutSchedules, #id, onDelete: KeyAction.setNull)();
  TextColumn get planNameSnapshot => text()();
  TextColumn get muscleGroupSnapshot => text()();
  TextColumn get localDate => text()();
  IntColumn get utcOffsetMinutesAtStart => integer()();
  IntColumn get startedAtUtc => integer()();
  IntColumn get endedAtUtc => integer().nullable()();
  TextColumn get status => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_session_exercises_session', columns: {#sessionId})
class SessionExercises extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().references(WorkoutSessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get exerciseId => text()
      .nullable()
      .references(Exercises, #id, onDelete: KeyAction.setNull)();
  TextColumn get exerciseNameSnapshot => text()();
  TextColumn get muscleGroupSnapshot => text()();
  TextColumn get trackingTypeSnapshot => text()();
  TextColumn get loadModeSnapshot => text()();
  IntColumn get sortOrder => integer()();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_set_entries_session_ex', columns: {#sessionExerciseId})
class SetEntries extends Table {
  TextColumn get id => text()();
  TextColumn get sessionExerciseId =>
      text().references(SessionExercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get setNumber => integer()();
  IntColumn get reps => integer().nullable()();
  RealColumn get weightKg => real().nullable()();
  IntColumn get durationSec => integer().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class BodyWeights extends Table {
  TextColumn get id => text()();
  TextColumn get measuredDate => text().unique()();
  RealColumn get weightKg => real()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAtUtc => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
