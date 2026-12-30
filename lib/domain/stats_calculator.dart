import '../core/constants/enums.dart';
import '../core/utils/date_utils.dart';

class CalcSet {
  const CalcSet({
    required this.isCompleted,
    this.reps,
    this.weightKg,
    this.durationSec,
  });

  final bool isCompleted;
  final int? reps;
  final double? weightKg;
  final int? durationSec;
}

class CalcExercise {
  const CalcExercise({
    required this.trackingTypeSnapshot,
    required this.loadModeSnapshot,
    required this.sets,
    this.exerciseId,
    this.exerciseNameSnapshot = '',
  });

  final String? exerciseId;
  final String exerciseNameSnapshot;
  final TrackingType trackingTypeSnapshot;
  final LoadMode loadModeSnapshot;
  final List<CalcSet> sets;
}

class CalcSession {
  const CalcSession({
    required this.id,
    required this.sourcePlanId,
    required this.planNameSnapshot,
    required this.muscleGroupSnapshot,
    required this.localDate,
    required this.startedAtUtc,
    required this.endedAtUtc,
    required this.status,
    required this.exercises,
  });

  final String id;
  final String? sourcePlanId;
  final String planNameSnapshot;
  final String muscleGroupSnapshot;
  final String localDate;
  final int startedAtUtc;
  final int? endedAtUtc;
  final SessionStatus status;
  final List<CalcExercise> exercises;

  int? get durationSec {
    if (status == SessionStatus.cancelled || endedAtUtc == null) return null;
    final diff = (endedAtUtc! - startedAtUtc) ~/ 1000;
    return diff < 0 ? 0 : diff;
  }
}

class VolumeMetrics {
  const VolumeMetrics({
    required this.tonnageKg,
    required this.hasWeightReps,
    required this.bodyweightReps,
    required this.durationTotalSec,
    required this.completedSets,
    required this.sessionCount,
    required this.totalWorkoutDurationSec,
  });

  final double tonnageKg;
  final bool hasWeightReps;
  final int bodyweightReps;
  final int durationTotalSec;
  final int completedSets;
  final int sessionCount;
  final int totalWorkoutDurationSec;

  static const empty = VolumeMetrics(
    tonnageKg: 0,
    hasWeightReps: false,
    bodyweightReps: 0,
    durationTotalSec: 0,
    completedSets: 0,
    sessionCount: 0,
    totalWorkoutDurationSec: 0,
  );
}

class MetricDelta {
  const MetricDelta({
    required this.current,
    required this.previous,
    required this.absolute,
    required this.percent,
  });

  final double current;
  final double previous;
  final double absolute;
  final double? percent;

  factory MetricDelta.compute(double current, double previous) {
    final abs = current - previous;
    final pct = previous == 0 ? null : (abs / previous) * 100.0;
    return MetricDelta(
      current: current,
      previous: previous,
      absolute: abs,
      percent: pct,
    );
  }
}

class PlanComparison {
  const PlanComparison({
    required this.planId,
    required this.planName,
    required this.current,
    required this.previous,
    required this.tonnageDelta,
    required this.bodyweightDelta,
    required this.durationExerciseDelta,
    required this.setsDelta,
    required this.workoutDurationDelta,
  });

  final String planId;
  final String planName;
  final VolumeMetrics current;
  final VolumeMetrics previous;
  final MetricDelta? tonnageDelta;
  final MetricDelta bodyweightDelta;
  final MetricDelta durationExerciseDelta;
  final MetricDelta setsDelta;
  final MetricDelta workoutDurationDelta;
}

class LocalDateRange {
  const LocalDateRange(this.startDate, this.endDate);
  final String startDate; // inclusive YYYY-MM-DD
  final String endDate; // inclusive YYYY-MM-DD

  bool contains(String localDate) =>
      localDate.compareTo(startDate) >= 0 && localDate.compareTo(endDate) <= 0;
}

class ExerciseSessionSummary {
  const ExerciseSessionSummary({
    required this.trackingType,
    required this.completedSets,
    required this.setsCompact,
    required this.tonnageKg,
    required this.maxWeightKg,
    required this.totalReps,
    required this.totalDurationSec,
    required this.bestDurationSec,
  });

  final TrackingType trackingType;
  final int completedSets;
  final String setsCompact;
  final double tonnageKg;
  final double maxWeightKg;
  final int totalReps;
  final int totalDurationSec;
  final int bestDurationSec;
}

enum ExerciseComparisonStatus {
  both,
  addedInCurrent,
  onlyInPrevious,
}

class ExerciseComparison {
  const ExerciseComparison({
    required this.name,
    required this.trackingType,
    required this.status,
    this.current,
    this.previous,
    this.tonnageDelta,
    this.maxWeightDelta,
    this.repsDelta,
    this.durationDelta,
  });

  final String name;
  final TrackingType trackingType;
  final ExerciseComparisonStatus status;
  final ExerciseSessionSummary? current;
  final ExerciseSessionSummary? previous;
  final MetricDelta? tonnageDelta;
  final MetricDelta? maxWeightDelta;
  final MetricDelta? repsDelta;
  final MetricDelta? durationDelta;
}

class SessionComparison {
  const SessionComparison({
    required this.currentSessionId,
    required this.currentDate,
    required this.previousSessionId,
    required this.previousDate,
    required this.exercises,
    required this.tonnageDelta,
    required this.setsDelta,
    required this.workoutDurationDelta,
  });

  final String currentSessionId;
  final String currentDate;
  final String previousSessionId;
  final String previousDate;
  final List<ExerciseComparison> exercises;
  final MetricDelta? tonnageDelta;
  final MetricDelta setsDelta;
  final MetricDelta workoutDurationDelta;
}

String formatSetsCompact(
  TrackingType trackingType,
  Iterable<CalcSet> sets, {
  bool completedOnly = true,
}) {
  final filtered =
      completedOnly ? sets.where((s) => s.isCompleted) : sets;
  final parts = <String>[];
  for (final s in filtered) {
    switch (trackingType) {
      case TrackingType.weightReps:
        final w = s.weightKg;
        final r = s.reps ?? 0;
        final wText = w == null
            ? '—'
            : (w == w.roundToDouble() ? '${w.toInt()}' : w.toStringAsFixed(1));
        parts.add('$wText×$r');
      case TrackingType.bodyweightReps:
        parts.add('${s.reps ?? 0}');
      case TrackingType.duration:
        parts.add('${s.durationSec ?? 0}с');
    }
  }
  if (parts.isEmpty) return '—';
  final joined = parts.join(' · ');
  return switch (trackingType) {
    TrackingType.weightReps => joined,
    TrackingType.bodyweightReps => '$joined повт.',
    TrackingType.duration => joined,
  };
}

abstract final class StatsCalculator {
  static double setTonnageKg({
    required TrackingType trackingTypeSnapshot,
    required CalcSet set,
  }) {
    if (!set.isCompleted) return 0;
    if (trackingTypeSnapshot != TrackingType.weightReps) return 0;
    final reps = set.reps ?? 0;
    final weight = set.weightKg ?? 0;
    if (reps <= 0 || weight <= 0) return 0;
    return reps * weight;
  }

  static VolumeMetrics calculateForSessions(
    Iterable<CalcSession> sessions,
  ) {
    var tonnage = 0.0;
    var hasWeightReps = false;
    var bwReps = 0;
    var durationExSec = 0;
    var completedSets = 0;
    var sessionCount = 0;
    var workoutDurationSec = 0;

    for (final s in sessions) {
      if (s.status != SessionStatus.completed) continue;
      sessionCount++;
      workoutDurationSec += s.durationSec ?? 0;

      for (final ex in s.exercises) {
        if (ex.trackingTypeSnapshot == TrackingType.weightReps) {
          hasWeightReps = true;
        }
        for (final set in ex.sets) {
          if (!set.isCompleted) continue;
          completedSets++;
          switch (ex.trackingTypeSnapshot) {
            case TrackingType.weightReps:
              tonnage += setTonnageKg(
                trackingTypeSnapshot: ex.trackingTypeSnapshot,
                set: set,
              );
            case TrackingType.bodyweightReps:
              bwReps += set.reps ?? 0;
            case TrackingType.duration:
              durationExSec += set.durationSec ?? 0;
          }
        }
      }
    }

    return VolumeMetrics(
      tonnageKg: tonnage,
      hasWeightReps: hasWeightReps,
      bodyweightReps: bwReps,
      durationTotalSec: durationExSec,
      completedSets: completedSets,
      sessionCount: sessionCount,
      totalWorkoutDurationSec: workoutDurationSec,
    );
  }

  static LocalDateRange periodRange(StatsPeriod period, DateTime anchor) {
    final day = DateTime(anchor.year, anchor.month, anchor.day);
    return switch (period) {
      StatsPeriod.day =>
        LocalDateRange(formatLocalDate(day), formatLocalDate(day)),
      StatsPeriod.week => LocalDateRange(
          formatLocalDate(startOfWeek(day)),
          formatLocalDate(endOfWeek(day)),
        ),
      StatsPeriod.month => LocalDateRange(
          formatLocalDate(startOfMonth(day)),
          formatLocalDate(endOfMonth(day)),
        ),
    };
  }

  static LocalDateRange previousPeriodRange(
    StatsPeriod period,
    DateTime anchor,
  ) {
    final day = DateTime(anchor.year, anchor.month, anchor.day);
    final prevAnchor = switch (period) {
      StatsPeriod.day => day.subtract(const Duration(days: 1)),
      StatsPeriod.week => day.subtract(const Duration(days: 7)),
      StatsPeriod.month => DateTime(day.year, day.month - 1, 1),
    };
    return periodRange(period, prevAnchor);
  }

  static List<PlanComparison> comparePlans({
    required Iterable<CalcSession> allSessions,
    required LocalDateRange currentRange,
    required LocalDateRange previousRange,
  }) {
    final completed = allSessions.where(
      (s) => s.status == SessionStatus.completed && s.sourcePlanId != null,
    );

    final planNames = <String, String>{};
    final currentByPlan = <String, List<CalcSession>>{};
    final previousByPlan = <String, List<CalcSession>>{};

    for (final s in completed) {
      final pid = s.sourcePlanId!;
      if (currentRange.contains(s.localDate)) {
        planNames[pid] = s.planNameSnapshot;
        (currentByPlan[pid] ??= []).add(s);
      } else if (previousRange.contains(s.localDate)) {
        planNames.putIfAbsent(pid, () => s.planNameSnapshot);
        (previousByPlan[pid] ??= []).add(s);
      }
    }

    final result = <PlanComparison>[];
    for (final entry in planNames.entries) {
      final pid = entry.key;
      final curMetrics = calculateForSessions(
        currentByPlan[pid] ?? const [],
      );
      final prevMetrics = calculateForSessions(
        previousByPlan[pid] ?? const [],
      );
      final hasWeight = curMetrics.hasWeightReps || prevMetrics.hasWeightReps;

      result.add(
        PlanComparison(
          planId: pid,
          planName: entry.value,
          current: curMetrics,
          previous: prevMetrics,
          tonnageDelta: hasWeight
              ? MetricDelta.compute(curMetrics.tonnageKg, prevMetrics.tonnageKg)
              : null,
          bodyweightDelta: MetricDelta.compute(
            curMetrics.bodyweightReps.toDouble(),
            prevMetrics.bodyweightReps.toDouble(),
          ),
          durationExerciseDelta: MetricDelta.compute(
            curMetrics.durationTotalSec.toDouble(),
            prevMetrics.durationTotalSec.toDouble(),
          ),
          setsDelta: MetricDelta.compute(
            curMetrics.completedSets.toDouble(),
            prevMetrics.completedSets.toDouble(),
          ),
          workoutDurationDelta: MetricDelta.compute(
            curMetrics.totalWorkoutDurationSec.toDouble(),
            prevMetrics.totalWorkoutDurationSec.toDouble(),
          ),
        ),
      );
    }

    result.sort((a, b) => a.planName.compareTo(b.planName));
    return result;
  }

  static ExerciseSessionSummary summarizeExercise(CalcExercise ex) {
    var completed = 0;
    var tonnage = 0.0;
    var maxWeight = 0.0;
    var totalReps = 0;
    var totalDur = 0;
    var bestDur = 0;

    for (final s in ex.sets) {
      if (!s.isCompleted) continue;
      completed++;
      switch (ex.trackingTypeSnapshot) {
        case TrackingType.weightReps:
          final w = s.weightKg ?? 0;
          final r = s.reps ?? 0;
          tonnage += setTonnageKg(
            trackingTypeSnapshot: ex.trackingTypeSnapshot,
            set: s,
          );
          if (w > maxWeight) maxWeight = w;
          totalReps += r;
        case TrackingType.bodyweightReps:
          totalReps += s.reps ?? 0;
        case TrackingType.duration:
          final d = s.durationSec ?? 0;
          totalDur += d;
          if (d > bestDur) bestDur = d;
      }
    }

    return ExerciseSessionSummary(
      trackingType: ex.trackingTypeSnapshot,
      completedSets: completed,
      setsCompact: formatSetsCompact(ex.trackingTypeSnapshot, ex.sets),
      tonnageKg: tonnage,
      maxWeightKg: maxWeight,
      totalReps: totalReps,
      totalDurationSec: totalDur,
      bestDurationSec: bestDur,
    );
  }

  static String _exerciseKey(CalcExercise ex) {
    if (ex.exerciseId != null && ex.exerciseId!.isNotEmpty) {
      return 'id:${ex.exerciseId}';
    }
    return 'name:${ex.exerciseNameSnapshot.trim().toLowerCase()}';
  }

  /// Compares two specific workout sessions exercise-by-exercise.
  /// Matches exercises by [CalcExercise.exerciseId] first, then by name.
  static SessionComparison compareSessions({
    required CalcSession current,
    required CalcSession previous,
  }) {
    final prevByKey = <String, CalcExercise>{};
    final prevOrder = <String>[];
    for (final ex in previous.exercises) {
      final k = _exerciseKey(ex);
      if (!prevByKey.containsKey(k)) {
        prevByKey[k] = ex;
        prevOrder.add(k);
      }
    }

    final matchedPrevKeys = <String>{};
    final exerciseComparisons = <ExerciseComparison>[];

    for (final curEx in current.exercises) {
      final curKey = _exerciseKey(curEx);
      final prevEx = prevByKey[curKey];
      final curSummary = summarizeExercise(curEx);

      if (prevEx != null) {
        matchedPrevKeys.add(curKey);
        final prevSummary = summarizeExercise(prevEx);
        final type = curEx.trackingTypeSnapshot;
        exerciseComparisons.add(
          ExerciseComparison(
            name: curEx.exerciseNameSnapshot.isNotEmpty
                ? curEx.exerciseNameSnapshot
                : prevEx.exerciseNameSnapshot,
            trackingType: type,
            status: ExerciseComparisonStatus.both,
            current: curSummary,
            previous: prevSummary,
            tonnageDelta: type == TrackingType.weightReps
                ? MetricDelta.compute(
                    curSummary.tonnageKg,
                    prevSummary.tonnageKg,
                  )
                : null,
            maxWeightDelta: type == TrackingType.weightReps
                ? MetricDelta.compute(
                    curSummary.maxWeightKg,
                    prevSummary.maxWeightKg,
                  )
                : null,
            repsDelta: type == TrackingType.bodyweightReps
                ? MetricDelta.compute(
                    curSummary.totalReps.toDouble(),
                    prevSummary.totalReps.toDouble(),
                  )
                : null,
            durationDelta: type == TrackingType.duration
                ? MetricDelta.compute(
                    curSummary.totalDurationSec.toDouble(),
                    prevSummary.totalDurationSec.toDouble(),
                  )
                : null,
          ),
        );
      } else {
        exerciseComparisons.add(
          ExerciseComparison(
            name: curEx.exerciseNameSnapshot,
            trackingType: curEx.trackingTypeSnapshot,
            status: ExerciseComparisonStatus.addedInCurrent,
            current: curSummary,
          ),
        );
      }
    }

    for (final k in prevOrder) {
      if (matchedPrevKeys.contains(k)) continue;
      final prevEx = prevByKey[k]!;
      exerciseComparisons.add(
        ExerciseComparison(
          name: prevEx.exerciseNameSnapshot,
          trackingType: prevEx.trackingTypeSnapshot,
          status: ExerciseComparisonStatus.onlyInPrevious,
          previous: summarizeExercise(prevEx),
        ),
      );
    }

    final curMetrics = calculateForSessions([current]);
    final prevMetrics = calculateForSessions([previous]);
    final hasWeight = curMetrics.hasWeightReps || prevMetrics.hasWeightReps;

    return SessionComparison(
      currentSessionId: current.id,
      currentDate: current.localDate,
      previousSessionId: previous.id,
      previousDate: previous.localDate,
      exercises: exerciseComparisons,
      tonnageDelta: hasWeight
          ? MetricDelta.compute(curMetrics.tonnageKg, prevMetrics.tonnageKg)
          : null,
      setsDelta: MetricDelta.compute(
        curMetrics.completedSets.toDouble(),
        prevMetrics.completedSets.toDouble(),
      ),
      workoutDurationDelta: MetricDelta.compute(
        curMetrics.totalWorkoutDurationSec.toDouble(),
        prevMetrics.totalWorkoutDurationSec.toDouble(),
      ),
    );
  }
}
