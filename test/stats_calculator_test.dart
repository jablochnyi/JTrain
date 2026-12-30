import 'package:flutter_test/flutter_test.dart';
import 'package:jtrain_v2/core/constants/enums.dart';
import 'package:jtrain_v2/domain/stats_calculator.dart';

void main() {
  group('StatsCalculator', () {
    test('counts only completed sets and ignores cancelled sessions', () {
      final completedSession = CalcSession(
        id: 's1',
        sourcePlanId: 'p1',
        planNameSnapshot: 'Грудь',
        muscleGroupSnapshot: 'Грудь',
        localDate: '2026-12-21',
        startedAtUtc: 1000,
        endedAtUtc: 3601000,
        status: SessionStatus.completed,
        exercises: [
          const CalcExercise(
            trackingTypeSnapshot: TrackingType.weightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [
              CalcSet(isCompleted: true, reps: 10, weightKg: 80),
              CalcSet(isCompleted: false, reps: 10, weightKg: 100), // ignored
            ],
          ),
          const CalcExercise(
            trackingTypeSnapshot: TrackingType.bodyweightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [
              CalcSet(isCompleted: true, reps: 15),
              CalcSet(isCompleted: false, reps: 20), // ignored
            ],
          ),
          const CalcExercise(
            trackingTypeSnapshot: TrackingType.duration,
            loadModeSnapshot: LoadMode.single,
            sets: [
              CalcSet(isCompleted: true, durationSec: 60),
              CalcSet(isCompleted: false, durationSec: 90), // ignored
            ],
          ),
        ],
      );

      final cancelledSession = CalcSession(
        id: 's2',
        sourcePlanId: 'p1',
        planNameSnapshot: 'Грудь',
        muscleGroupSnapshot: 'Грудь',
        localDate: '2026-12-22',
        startedAtUtc: 1000,
        endedAtUtc: 500000,
        status: SessionStatus.cancelled,
        exercises: const [
          CalcExercise(
            trackingTypeSnapshot: TrackingType.weightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [CalcSet(isCompleted: true, reps: 10, weightKg: 120)],
          ),
        ],
      );

      final m = StatsCalculator.calculateForSessions(
        [completedSession, cancelledSession],
      );

      expect(m.sessionCount, 1);
      expect(m.completedSets, 3);
      expect(m.tonnageKg, 800);
      expect(m.hasWeightReps, true);
      expect(m.bodyweightReps, 15);
      expect(m.durationTotalSec, 60);
      expect(m.totalWorkoutDurationSec, 3600);
      expect(cancelledSession.durationSec, isNull);
    });

    test('calculates tonnage as entered weight without 2x dumbbell multiplier',
        () {
      final session = CalcSession(
        id: 's1',
        sourcePlanId: 'p1',
        planNameSnapshot: 'Плечи',
        muscleGroupSnapshot: 'Плечи',
        localDate: '2026-12-23',
        startedAtUtc: 0,
        endedAtUtc: 1800000,
        status: SessionStatus.completed,
        exercises: const [
          CalcExercise(
            trackingTypeSnapshot: TrackingType.weightReps,
            loadModeSnapshot: LoadMode.perHandPair,
            sets: [
              CalcSet(isCompleted: true, reps: 12, weightKg: 15),
            ],
          ),
        ],
      );

      final metrics = StatsCalculator.calculateForSessions([session]);
      expect(metrics.tonnageKg, 180);
    });

    test('period ranges align to local_date week (Mon..Sun) and month', () {
      // 2026-12-25 is Friday.
      final anchor = DateTime(2026, 12, 25);
      final week = StatsCalculator.periodRange(StatsPeriod.week, anchor);
      final prevWeek =
          StatsCalculator.previousPeriodRange(StatsPeriod.week, anchor);
      final month = StatsCalculator.periodRange(StatsPeriod.month, anchor);

      expect(week.startDate, '2026-12-21');
      expect(week.endDate, '2026-12-27');
      expect(prevWeek.startDate, '2026-12-14');
      expect(prevWeek.endDate, '2026-12-20');
      expect(month.startDate, '2026-12-01');
      expect(month.endDate, '2026-12-31');
    });

    test('compares plans across periods and marks tonnage N/A when no weight',
        () {
      final sessions = [
        CalcSession(
          id: 'w1',
          sourcePlanId: 'p-weight',
          planNameSnapshot: 'Силовая',
          muscleGroupSnapshot: 'Грудь',
          localDate: '2026-12-15',
          startedAtUtc: 0,
          endedAtUtc: 3600000,
          status: SessionStatus.completed,
          exercises: const [
            CalcExercise(
              trackingTypeSnapshot: TrackingType.weightReps,
              loadModeSnapshot: LoadMode.single,
              sets: [CalcSet(isCompleted: true, reps: 10, weightKg: 100)],
            ),
          ],
        ),
        CalcSession(
          id: 'w2',
          sourcePlanId: 'p-weight',
          planNameSnapshot: 'Силовая',
          muscleGroupSnapshot: 'Грудь',
          localDate: '2026-12-22',
          startedAtUtc: 0,
          endedAtUtc: 3900000,
          status: SessionStatus.completed,
          exercises: const [
            CalcExercise(
              trackingTypeSnapshot: TrackingType.weightReps,
              loadModeSnapshot: LoadMode.single,
              sets: [CalcSet(isCompleted: true, reps: 12, weightKg: 100)],
            ),
          ],
        ),
        CalcSession(
          id: 'b1',
          sourcePlanId: 'p-bw',
          planNameSnapshot: 'Турник',
          muscleGroupSnapshot: 'Спина',
          localDate: '2026-12-23',
          startedAtUtc: 0,
          endedAtUtc: 1800000,
          status: SessionStatus.completed,
          exercises: const [
            CalcExercise(
              trackingTypeSnapshot: TrackingType.bodyweightReps,
              loadModeSnapshot: LoadMode.single,
              sets: [CalcSet(isCompleted: true, reps: 30)],
            ),
          ],
        ),
      ];

      final anchor = DateTime(2026, 12, 25);
      final cmps = StatsCalculator.comparePlans(
        allSessions: sessions,
        currentRange: StatsCalculator.periodRange(StatsPeriod.week, anchor),
        previousRange:
            StatsCalculator.previousPeriodRange(StatsPeriod.week, anchor),
      );

      expect(cmps.length, 2);
      final weightCmp = cmps.firstWhere((c) => c.planId == 'p-weight');
      expect(weightCmp.tonnageDelta?.absolute, 200);
      expect(weightCmp.tonnageDelta?.percent, closeTo(20.0, 0.01));

      final bwCmp = cmps.firstWhere((c) => c.planId == 'p-bw');
      expect(bwCmp.tonnageDelta, isNull);
      expect(bwCmp.bodyweightDelta.current, 30);
    });

    test('compares two sessions exercise-by-exercise with deltas', () {
      final previous = CalcSession(
        id: 's-prev',
        sourcePlanId: 'p1',
        planNameSnapshot: 'Грудь',
        muscleGroupSnapshot: 'Грудь',
        localDate: '2026-12-18',
        startedAtUtc: 0,
        endedAtUtc: 3600000,
        status: SessionStatus.completed,
        exercises: const [
          CalcExercise(
            exerciseId: 'e1',
            exerciseNameSnapshot: 'Жим штанги лёжа',
            trackingTypeSnapshot: TrackingType.weightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [
              CalcSet(isCompleted: true, weightKg: 60, reps: 10),
              CalcSet(isCompleted: true, weightKg: 60, reps: 10),
            ],
          ),
          CalcExercise(
            exerciseId: 'e2',
            exerciseNameSnapshot: 'Отжимания',
            trackingTypeSnapshot: TrackingType.bodyweightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [CalcSet(isCompleted: true, reps: 15)],
          ),
          CalcExercise(
            exerciseId: 'e3',
            exerciseNameSnapshot: 'Планка',
            trackingTypeSnapshot: TrackingType.duration,
            loadModeSnapshot: LoadMode.single,
            sets: [CalcSet(isCompleted: true, durationSec: 45)],
          ),
        ],
      );

      final current = CalcSession(
        id: 's-cur',
        sourcePlanId: 'p1',
        planNameSnapshot: 'Грудь',
        muscleGroupSnapshot: 'Грудь',
        localDate: '2026-12-25',
        startedAtUtc: 10000,
        endedAtUtc: 3910000,
        status: SessionStatus.completed,
        exercises: const [
          CalcExercise(
            exerciseId: 'e1',
            exerciseNameSnapshot: 'Жим штанги лёжа',
            trackingTypeSnapshot: TrackingType.weightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [
              CalcSet(isCompleted: true, weightKg: 65, reps: 10),
              CalcSet(isCompleted: true, weightKg: 65, reps: 10),
              CalcSet(isCompleted: false, weightKg: 70, reps: 5), // ignored
            ],
          ),
          CalcExercise(
            exerciseId: 'e2',
            exerciseNameSnapshot: 'Отжимания',
            trackingTypeSnapshot: TrackingType.bodyweightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [CalcSet(isCompleted: true, reps: 20)],
          ),
          CalcExercise(
            exerciseId: 'e4',
            exerciseNameSnapshot: 'Разводка',
            trackingTypeSnapshot: TrackingType.weightReps,
            loadModeSnapshot: LoadMode.single,
            sets: [CalcSet(isCompleted: true, weightKg: 12, reps: 12)],
          ),
        ],
      );

      final cmp = StatsCalculator.compareSessions(
        current: current,
        previous: previous,
      );

      expect(cmp.exercises.length, 4);
      final bench = cmp.exercises.firstWhere((e) => e.name == 'Жим штанги лёжа');
      expect(bench.status, ExerciseComparisonStatus.both);
      expect(bench.maxWeightDelta?.absolute, 5);
      expect(bench.tonnageDelta?.absolute, 100);
      expect(bench.current?.setsCompact, '65×10 · 65×10');
      expect(bench.previous?.setsCompact, '60×10 · 60×10');

      final pushups = cmp.exercises.firstWhere((e) => e.name == 'Отжимания');
      expect(pushups.repsDelta?.absolute, 5);

      final added = cmp.exercises.firstWhere((e) => e.name == 'Разводка');
      expect(added.status, ExerciseComparisonStatus.addedInCurrent);

      final skipped = cmp.exercises.firstWhere((e) => e.name == 'Планка');
      expect(skipped.status, ExerciseComparisonStatus.onlyInPrevious);
    });
  });
}
