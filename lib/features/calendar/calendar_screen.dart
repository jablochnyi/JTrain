import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/workout_repository.dart';
import '../../domain/schedule_resolver.dart';
import '../history/session_detail_screen.dart';
import '../workout/active_workout_screen.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDay = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  bool _weekMode = false;

  void _shiftPeriod(int delta) {
    setState(() {
      if (_weekMode) {
        _selectedDay = _selectedDay.add(Duration(days: delta * 7));
        _focusedMonth = DateTime(_selectedDay.year, _selectedDay.month);
      } else {
        _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta);
      }
    });
  }

  Future<void> _editBodyWeight(String dateYmd, BodyWeight? existing) async {
    final weightCtrl = TextEditingController(
      text: existing == null ? '' : existing.weightKg.toStringAsFixed(1),
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Вес тела (${formatDisplayDate(dateYmd)})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: weightCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Вес (кг)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration:
                  const InputDecoration(labelText: 'Заметка (необязательно)'),
            ),
          ],
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                await ref
                    .read(workoutRepositoryProvider)
                    .deleteBodyWeight(existing.id);
                if (ctx.mounted) Navigator.pop(ctx, false);
              },
              child: const Text('Удалить'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final val = double.tryParse(weightCtrl.text.trim().replaceAll(',', '.'));
    if (val == null || val <= 0 || val > 500) return;
    await ref.read(workoutRepositoryProvider).upsertBodyWeight(
          measuredDate: dateYmd,
          weightKg: val,
          note: noteCtrl.text,
        );
  }

  Future<void> _rescheduleOccurrence(ResolvedScheduleOccurrence occ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseLocalDate(occ.localDate).add(const Duration(days: 1)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    await ref.read(workoutRepositoryProvider).addScheduleException(
          scheduleId: occ.scheduleId,
          exceptionDate: occ.originalDate ?? occ.localDate,
          action: ExceptionAction.rescheduled,
          newDate: formatLocalDate(picked),
        );
  }

  @override
  Widget build(BuildContext context) {
    final revision = ref.watch(calendarRevisionProvider).value ?? 0;
    final plans = ref.watch(plansProvider).value ?? const <PlanWithDetails>[];
    final planMap = {for (final p in plans) p.plan.id: p};
    final sessions =
        ref.watch(allSessionsProvider).value ?? const <SessionWithDetails>[];
    final weights = ref.watch(bodyWeightsProvider).value ?? const <BodyWeight>[];
    final weightByDate = {for (final w in weights) w.measuredDate: w};

    final rangeStart = _weekMode
        ? formatLocalDate(startOfWeek(_selectedDay))
        : formatLocalDate(startOfWeek(startOfMonth(_focusedMonth)));
    final rangeEnd = _weekMode
        ? formatLocalDate(endOfWeek(_selectedDay))
        : formatLocalDate(endOfWeek(endOfMonth(_focusedMonth)));

    return FutureBuilder<List<ResolvedScheduleOccurrence>>(
      key: ValueKey('$rangeStart-$rangeEnd-$revision'),
      future: ref
          .read(workoutRepositoryProvider)
          .getScheduleOccurrences(rangeStart, rangeEnd),
      builder: (ctx, snap) {
        final occurrences = snap.data ?? const <ResolvedScheduleOccurrence>[];
        final occByDate = <String, List<ResolvedScheduleOccurrence>>{};
        for (final o in occurrences) {
          (occByDate[o.localDate] ??= []).add(o);
        }
        final completedByDate = <String, List<SessionWithDetails>>{};
        for (final s in sessions) {
          if (SessionStatus.fromDb(s.session.status) ==
              SessionStatus.completed) {
            (completedByDate[s.session.localDate] ??= []).add(s);
          }
        }

        final selectedYmd = formatLocalDate(_selectedDay);
        final dayOccs = occByDate[selectedYmd] ?? const [];
        final daySessions = completedByDate[selectedYmd] ?? const [];
        final dayWeight = weightByDate[selectedYmd];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildHeader(),
            const SizedBox(height: 10),
            _buildLegend(),
            const SizedBox(height: 8),
            _buildGrid(
              startDate: parseLocalDate(rangeStart),
              endDate: parseLocalDate(rangeEnd),
              occByDate: occByDate,
              completedByDate: completedByDate,
              weightByDate: weightByDate,
            ),
            const SizedBox(height: 16),
            Text(
              formatDisplayDate(selectedYmd),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.monitor_weight_outlined),
                title: Text(
                  dayWeight == null
                      ? 'Вес тела не указан'
                      : formatWeightKg(dayWeight.weightKg),
                  style: tnum(const TextStyle(fontWeight: FontWeight.w600)),
                ),
                subtitle: dayWeight != null && dayWeight.note.isNotEmpty
                    ? Text(dayWeight.note)
                    : null,
                trailing: OutlinedButton(
                  onPressed: () => _editBodyWeight(selectedYmd, dayWeight),
                  child: Text(dayWeight == null ? 'Записать' : 'Изменить'),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (dayOccs.isNotEmpty) ...[
              const Text(
                'Запланировано',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const SizedBox(height: 6),
              for (final occ in dayOccs)
                if (planMap.containsKey(occ.planId))
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        planMap[occ.planId]!.plan.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${planMap[occ.planId]!.muscleGroup.name}'
                        '${occ.isRescheduled ? ' · перенесено' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Начать',
                            icon: const Icon(Icons.play_arrow),
                            onPressed: () async {
                              final sid = await ref
                                  .read(workoutRepositoryProvider)
                                  .startSessionFromPlan(
                                    planId: occ.planId,
                                    scheduleId: occ.scheduleId,
                                    localDateOverride: selectedYmd,
                                  );
                              if (!context.mounted) return;
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  fullscreenDialog: true,
                                  builder: (_) =>
                                      ActiveWorkoutScreen(sessionId: sid),
                                ),
                              );
                            },
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'skip') {
                                await ref
                                    .read(workoutRepositoryProvider)
                                    .addScheduleException(
                                      scheduleId: occ.scheduleId,
                                      exceptionDate:
                                          occ.originalDate ?? occ.localDate,
                                      action: ExceptionAction.skip,
                                    );
                              } else if (v == 'move') {
                                await _rescheduleOccurrence(occ);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'move',
                                child: Text('Перенести'),
                              ),
                              PopupMenuItem(
                                value: 'skip',
                                child: Text('Пропустить дату'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
            if (daySessions.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text(
                'Завершённые тренировки',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const SizedBox(height: 6),
              for (final s in daySessions)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      s.session.planNameSnapshot,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${s.session.muscleGroupSnapshot} · '
                      '${formatDurationSec(s.toCalcSession().durationSec)}',
                      style: tnum(const TextStyle(fontSize: 12)),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SessionDetailScreen(sessionId: s.session.id),
                        ),
                      );
                    },
                  ),
                ),
            ],
            if (dayOccs.isEmpty && daySessions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'На эту дату тренировок нет.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildHeader() {
    final label = _weekMode
        ? 'Неделя ${formatShortDate(formatLocalDate(startOfWeek(_selectedDay)))}'
        : '${monthNamesRu[_focusedMonth.month - 1]} ${_focusedMonth.year}';
    return Row(
      children: [
        IconButton(
          onPressed: () => _shiftPeriod(-1),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
        IconButton(
          onPressed: () => _shiftPeriod(1),
          icon: const Icon(Icons.chevron_right),
        ),
        OutlinedButton(
          onPressed: () => setState(() => _weekMode = !_weekMode),
          child: Text(_weekMode ? 'Месяц' : 'Неделя'),
        ),
      ],
    );
  }

  Widget _buildLegend() {
    final fg = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _legendItem(
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: fg, width: 1.5),
            ),
          ),
          'План',
        ),
        const SizedBox(width: 14),
        _legendItem(
          Container(width: 8, height: 8, color: fg),
          'Тренировка',
        ),
        const SizedBox(width: 14),
        _legendItem(
          Transform.rotate(
            angle: 0.785398,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                border: Border.all(color: fg, width: 1.3),
              ),
            ),
          ),
          'Вес',
        ),
      ],
    );
  }

  Widget _legendItem(Widget shape, String text) {
    return Row(
      children: [
        shape,
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Widget _buildGrid({
    required DateTime startDate,
    required DateTime endDate,
    required Map<String, List<ResolvedScheduleOccurrence>> occByDate,
    required Map<String, List<SessionWithDetails>> completedByDate,
    required Map<String, BodyWeight> weightByDate,
  }) {
    final days = <DateTime>[];
    for (var d = startDate;
        !d.isAfter(endDate);
        d = d.add(const Duration(days: 1))) {
      days.add(d);
    }
    final theme = Theme.of(context);
    final today = DateTime.now();

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          Row(
            children: [
              for (final wd in weekdayShortRu)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        wd,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1.0,
            ),
            itemCount: days.length,
            itemBuilder: (ctx, i) {
              final d = days[i];
              final ymd = formatLocalDate(d);
              final isSelected = isSameDay(d, _selectedDay);
              final isToday = isSameDay(d, today);
              final inMonth = _weekMode || d.month == _focusedMonth.month;
              final hasPlan = (occByDate[ymd] ?? const []).isNotEmpty;
              final hasDone = (completedByDate[ymd] ?? const []).isNotEmpty;
              final hasWeight = weightByDate.containsKey(ymd);
              final markerColor =
                  isSelected ? theme.colorScheme.onPrimary : theme.colorScheme.primary;

              return InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => setState(() => _selectedDay = d),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: isToday && !isSelected
                        ? Border.all(color: theme.colorScheme.primary, width: 1.2)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${d.day}',
                        style: tnum(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected || isToday
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? theme.colorScheme.onPrimary
                                : (inMonth
                                    ? theme.colorScheme.onSurface
                                    : theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.45)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (hasPlan)
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: markerColor, width: 1.2),
                              ),
                            ),
                          if (hasDone)
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              color: markerColor,
                            ),
                          if (hasWeight)
                            Transform.rotate(
                              angle: 0.785398,
                              child: Container(
                                width: 4.5,
                                height: 4.5,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 1.5),
                                decoration: BoxDecoration(
                                  border:
                                      Border.all(color: markerColor, width: 1.1),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
