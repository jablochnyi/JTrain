import 'package:flutter_test/flutter_test.dart';
import 'package:jtrain_v2/core/constants/enums.dart';
import 'package:jtrain_v2/core/utils/date_utils.dart';
import 'package:jtrain_v2/domain/schedule_resolver.dart';

void main() {
  group('ScheduleResolver', () {
    test('expands weekly schedule and applies skip & rescheduled exceptions',
        () {
      // Mon (1) and Wed (3)
      final mask = weekdayToBit(1) | weekdayToBit(3);
      final rules = [
        ScheduleRule(
          id: 'r1',
          planId: 'p1',
          scheduleType: ScheduleType.weekly,
          isActive: true,
          weekdayMask: mask,
          startDate: '2026-12-01',
        ),
      ];
      final exceptions = [
        // 2026-12-02 is Wed -> skip
        const ScheduleExceptionRule(
          scheduleId: 'r1',
          exceptionDate: '2026-12-02',
          action: ExceptionAction.skip,
        ),
        // 2026-12-07 is Mon -> move to 2026-12-08 (Tue)
        const ScheduleExceptionRule(
          scheduleId: 'r1',
          exceptionDate: '2026-12-07',
          action: ExceptionAction.rescheduled,
          newDate: '2026-12-08',
        ),
      ];

      final occs = ScheduleResolver.resolveForRange(
        schedules: rules,
        exceptions: exceptions,
        rangeStart: '2026-12-01',
        rangeEnd: '2026-12-10',
      );

      expect(occs.map((e) => e.localDate).toList(), [
        '2026-12-08',
        '2026-12-09',
      ]);
      expect(occs.first.isRescheduled, true);
      expect(occs.first.originalDate, '2026-12-07');
    });

    test('supports one_off schedule and respects endDate', () {
      final rules = [
        const ScheduleRule(
          id: 'r-one',
          planId: 'p2',
          scheduleType: ScheduleType.oneOff,
          isActive: true,
          scheduledDate: '2026-12-15',
        ),
        ScheduleRule(
          id: 'r-inactive',
          planId: 'p3',
          scheduleType: ScheduleType.oneOff,
          isActive: false,
          scheduledDate: '2026-12-16',
        ),
      ];

      final occs = ScheduleResolver.resolveForRange(
        schedules: rules,
        exceptions: const [],
        rangeStart: '2026-12-10',
        rangeEnd: '2026-12-20',
      );

      expect(occs.length, 1);
      expect(occs.first.planId, 'p2');
      expect(occs.first.localDate, '2026-12-15');
    });
  });
}
