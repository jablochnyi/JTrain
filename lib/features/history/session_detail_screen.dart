import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/stats_calculator.dart';
import '../stats/session_comparison_view.dart';
import '../workout/active_workout_screen.dart';

class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.sessionId});
  final String sessionId;

  Future<void> _editEndedAt(
    BuildContext context,
    WidgetRef ref,
    WorkoutSession session,
  ) async {
    final startLocal =
        DateTime.fromMillisecondsSinceEpoch(session.startedAtUtc, isUtc: true)
            .toLocal();
    final initial = session.endedAtUtc != null
        ? DateTime.fromMillisecondsSinceEpoch(session.endedAtUtc!, isUtc: true)
            .toLocal()
        : startLocal.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(startLocal) ? startLocal : initial,
      firstDate: DateTime(startLocal.year, startLocal.month, startLocal.day),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !context.mounted) return;
    final combinedLocal =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final endedUtc = combinedLocal.toUtc().millisecondsSinceEpoch;
    if (endedUtc < session.startedAtUtc) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Время окончания не может быть раньше начала.'),
        ),
      );
      return;
    }
    await ref.read(workoutRepositoryProvider).updateSessionEndedAt(
          sessionId: session.id,
          endedAtUtc: endedUtc,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailsAsync = ref.watch(sessionDetailsProvider(sessionId));
    final theme = Theme.of(context);

    return detailsAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Детали тренировки')),
        body: Center(child: Text('Ошибка: $e')),
      ),
      data: (details) {
        if (details == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Детали тренировки')),
            body: const Center(child: Text('Сессия не найдена')),
          );
        }

        final s = details.session;
        final calc = details.toCalcSession();
        final status = SessionStatus.fromDb(s.status);
        final metrics = StatsCalculator.calculateForSessions([calc]);

        final allSessions = ref.watch(allSessionsProvider).value ?? const [];
        CalcSession? previousOfSamePlan;
        if (s.sourcePlanId != null && status == SessionStatus.completed) {
          for (final candidate in allSessions) {
            if (candidate.session.id == s.id) continue;
            if (SessionStatus.fromDb(candidate.session.status) !=
                SessionStatus.completed) {
              continue;
            }
            if (candidate.session.sourcePlanId != s.sourcePlanId) continue;
            if (candidate.session.startedAtUtc <= s.startedAtUtc) {
              previousOfSamePlan = candidate.toCalcSession();
              break;
            }
          }
        }
        final comparison = previousOfSamePlan == null
            ? null
            : StatsCalculator.compareSessions(
                current: calc,
                previous: previousOfSamePlan,
              );

        return Scaffold(
          appBar: AppBar(
            title: Text(s.planNameSnapshot),
            actions: [
              IconButton(
                tooltip: 'Удалить сессию',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Удалить тренировку?'),
                      content: const Text(
                        'Запись и все подходы этой сессии будут удалены.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Отмена'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Удалить'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) {
                    await ref
                        .read(workoutRepositoryProvider)
                        .deleteSession(s.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatDisplayDate(s.localDate)} · ${s.muscleGroupSnapshot}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Статус: ${status.labelRu}',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Начало: ${formatDateTimeFromUtcMs(s.startedAtUtc)}',
                        style: tnum(const TextStyle(fontSize: 13)),
                      ),
                      Text(
                        'Окончание: ${s.endedAtUtc == null ? '—' : formatDateTimeFromUtcMs(s.endedAtUtc!)}',
                        style: tnum(const TextStyle(fontSize: 13)),
                      ),
                      Text(
                        'Длительность: ${formatDurationSec(calc.durationSec)}',
                        style: tnum(
                          const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (metrics.hasWeightReps)
                            Chip(
                              label: Text(
                                'Тоннаж: ${formatNumber(metrics.tonnageKg)} кг',
                                style: tnum(const TextStyle(fontSize: 12)),
                              ),
                            ),
                          if (metrics.bodyweightReps > 0)
                            Chip(
                              label: Text(
                                'Свой вес: ${metrics.bodyweightReps} повт.',
                                style: tnum(const TextStyle(fontSize: 12)),
                              ),
                            ),
                          if (metrics.durationTotalSec > 0)
                            Chip(
                              label: Text(
                                'Время упр.: ${metrics.durationTotalSec} сек',
                                style: tnum(const TextStyle(fontSize: 12)),
                              ),
                            ),
                          Chip(
                            label: Text(
                              'Вып. подходов: ${metrics.completedSets}',
                              style: tnum(const TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _editEndedAt(context, ref, s),
                              icon: const Icon(Icons.edit_calendar, size: 16),
                              label: const Text('Изменить окончание'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () async {
                                final newId = await ref
                                    .read(workoutRepositoryProvider)
                                    .repeatSession(s.id);
                                if (!context.mounted) return;
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    fullscreenDialog: true,
                                    builder: (_) => ActiveWorkoutScreen(
                                      sessionId: newId,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.replay, size: 16),
                              label: const Text('Повторить'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (s.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(s.notes),
                  ),
                ),
              ],
              if (comparison != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Сравнение с прошлой тренировкой',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                SessionComparisonView(comparison: comparison),
              ],
              const SizedBox(height: 16),
              for (final ex in details.exercises) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ex.exercise.exerciseNameSnapshot,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        for (final st in ex.sets)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                Icon(
                                  st.isCompleted
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${st.setNumber}. '
                                  '${_formatSet(ex.exercise.trackingTypeSnapshot, st)}',
                                  style: tnum(const TextStyle(fontSize: 13)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  String _formatSet(String trackingRaw, SetEntry st) {
    final t = TrackingType.fromDb(trackingRaw);
    return switch (t) {
      TrackingType.weightReps =>
        '${formatWeightKg(st.weightKg)} × ${st.reps ?? 0} повт.',
      TrackingType.bodyweightReps => '${st.reps ?? 0} повт.',
      TrackingType.duration => '${st.durationSec ?? 0} сек',
    };
  }
}
