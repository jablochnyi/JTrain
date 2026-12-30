import '../core/constants/enums.dart';
import '../core/utils/date_utils.dart';

class ScheduleRule {
  const ScheduleRule({
    required this.id,
    required this.planId,
    required this.scheduleType,
    required this.isActive,
    this.scheduledDate,
    this.weekdayMask,
    this.startDate,
    this.endDate,
  });

  final String id;
  final String planId;
  final ScheduleType scheduleType;
  final bool isActive;
  final String? scheduledDate;
  final int? weekdayMask;
  final String? startDate;
  final String? endDate;
}

class ScheduleExceptionRule {
  const ScheduleExceptionRule({
    required this.scheduleId,
    required this.exceptionDate,
    required this.action,
    this.newDate,
  });

  final String scheduleId;
  final String exceptionDate;
  final ExceptionAction action;
  final String? newDate;
}

class ResolvedScheduleOccurrence {
  const ResolvedScheduleOccurrence({
    required this.scheduleId,
    required this.planId,
    required this.localDate,
    required this.isRescheduled,
    this.originalDate,
  });

  final String scheduleId;
  final String planId;
  final String localDate;
  final bool isRescheduled;
  final String? originalDate;
}

abstract final class ScheduleResolver {
  static List<ResolvedScheduleOccurrence> resolveForRange({
    required Iterable<ScheduleRule> schedules,
    required Iterable<ScheduleExceptionRule> exceptions,
    required String rangeStart,
    required String rangeEnd,
  }) {
    final startDt = parseLocalDate(rangeStart);
    final endDt = parseLocalDate(rangeEnd);
    final exceptionsBySchedule = <String, List<ScheduleExceptionRule>>{};
    for (final ex in exceptions) {
      (exceptionsBySchedule[ex.scheduleId] ??= []).add(ex);
    }

    final result = <ResolvedScheduleOccurrence>[];

    for (final rule in schedules) {
      if (!rule.isActive) continue;
      final ruleExceptions = exceptionsBySchedule[rule.id] ?? const [];
      final exceptionByDate = <String, ScheduleExceptionRule>{
        for (final ex in ruleExceptions) ex.exceptionDate: ex,
      };

      // Handle rescheduled targets that land inside [rangeStart, rangeEnd].
      for (final ex in ruleExceptions) {
        if (ex.action == ExceptionAction.rescheduled &&
            ex.newDate != null &&
            ex.newDate!.compareTo(rangeStart) >= 0 &&
            ex.newDate!.compareTo(rangeEnd) <= 0) {
          result.add(
            ResolvedScheduleOccurrence(
              scheduleId: rule.id,
              planId: rule.planId,
              localDate: ex.newDate!,
              isRescheduled: true,
              originalDate: ex.exceptionDate,
            ),
          );
        }
      }

      if (rule.scheduleType == ScheduleType.oneOff) {
        final date = rule.scheduledDate;
        if (date == null) continue;
        if (date.compareTo(rangeStart) < 0 || date.compareTo(rangeEnd) > 0) {
          continue;
        }
        if (exceptionByDate.containsKey(date)) {
          continue; // skipped or moved to newDate
        }
        result.add(
          ResolvedScheduleOccurrence(
            scheduleId: rule.id,
            planId: rule.planId,
            localDate: date,
            isRescheduled: false,
          ),
        );
      } else {
        final mask = rule.weekdayMask ?? 0;
        if (mask == 0) continue;
        for (var dt = startDt;
            !dt.isAfter(endDt);
            dt = dt.add(const Duration(days: 1))) {
          final ymd = formatLocalDate(dt);
          if (rule.startDate != null && ymd.compareTo(rule.startDate!) < 0) {
            continue;
          }
          if (rule.endDate != null && ymd.compareTo(rule.endDate!) > 0) {
            continue;
          }
          if (!maskIncludesWeekday(mask, dt.weekday)) continue;
          if (exceptionByDate.containsKey(ymd)) continue;
          result.add(
            ResolvedScheduleOccurrence(
              scheduleId: rule.id,
              planId: rule.planId,
              localDate: ymd,
              isRescheduled: false,
            ),
          );
        }
      }
    }

    result.sort((a, b) => a.localDate.compareTo(b.localDate));
    return result;
  }
}
