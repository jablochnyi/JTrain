import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/workout_repository.dart';

class ScheduleSheet extends ConsumerStatefulWidget {
  const ScheduleSheet({super.key, required this.planDetails});
  final PlanWithDetails planDetails;

  @override
  ConsumerState<ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends ConsumerState<ScheduleSheet> {
  ScheduleType _type = ScheduleType.weekly;
  int _weekdayMask = weekdayToBit(1) | weekdayToBit(3) | weekdayToBit(5);
  DateTime _selectedDate = DateTime.now();

  Future<void> _addRule() async {
    final repo = ref.read(workoutRepositoryProvider);
    if (_type == ScheduleType.oneOff) {
      await repo.addOneOffSchedule(
        planId: widget.planDetails.plan.id,
        scheduledDate: formatLocalDate(_selectedDate),
      );
    } else {
      if (_weekdayMask == 0) return;
      await repo.addWeeklySchedule(
        planId: widget.planDetails.plan.id,
        weekdayMask: _weekdayMask,
        startDate: formatLocalDate(_selectedDate),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final schedules = widget.planDetails.schedules;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Расписание: ${widget.planDetails.plan.name}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              if (schedules.isNotEmpty) ...[
                const Text(
                  'Действующие правила',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 6),
                for (final s in schedules) _buildExistingRule(s),
                const Divider(height: 24),
              ],
              const Text(
                'Добавить правило',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
              ),
              const SizedBox(height: 8),
              SegmentedButton<ScheduleType>(
                segments: const [
                  ButtonSegment(
                    value: ScheduleType.weekly,
                    label: Text('По дням недели'),
                  ),
                  ButtonSegment(
                    value: ScheduleType.oneOff,
                    label: Text('Разовая дата'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 12),
              if (_type == ScheduleType.weekly) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      FilterChip(
                        label: Text(weekdayShortRu[day - 1]),
                        selected: maskIncludesWeekday(_weekdayMask, day),
                        onSelected: (_) => setState(
                          () => _weekdayMask =
                              toggleWeekdayBit(_weekdayMask, day),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text(
                  _type == ScheduleType.weekly
                      ? 'Начать с: ${formatDisplayDate(formatLocalDate(_selectedDate))}'
                      : 'Дата: ${formatDisplayDate(formatLocalDate(_selectedDate))}',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _addRule,
                child: const Text('Сохранить в расписание'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExistingRule(WorkoutSchedule s) {
    final type = ScheduleType.fromDb(s.scheduleType);
    final label = type == ScheduleType.oneOff
        ? 'Разово: ${s.scheduledDate != null ? formatDisplayDate(s.scheduledDate!) : '—'}'
        : 'Еженедельно: ${formatWeekdayMask(s.weekdayMask ?? 0)}';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        title: Text(label),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: () async {
            await ref.read(workoutRepositoryProvider).deleteSchedule(s.id);
            if (mounted) Navigator.pop(context);
          },
        ),
      ),
    );
  }
}
