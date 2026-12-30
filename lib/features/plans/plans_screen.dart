import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/workout_repository.dart';
import '../workout/active_workout_screen.dart';
import 'exercises_screen.dart';
import 'plan_editor_screen.dart';
import 'schedule_sheet.dart';

class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});

  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  bool _showArchived = false;

  Future<void> _startPlan(String planId) async {
    final sessionId = await ref
        .read(workoutRepositoryProvider)
        .startSessionFromPlan(planId: planId);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ActiveWorkoutScreen(sessionId: sessionId),
      ),
    );
  }

  Future<void> _startEmpty() async {
    final sessionId =
        await ref.read(workoutRepositoryProvider).startEmptySession();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ActiveWorkoutScreen(sessionId: sessionId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(plansProvider);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PlanEditorScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Новый план'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ExercisesScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.fitness_center, size: 18),
                label: const Text('Упражнения'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              TextButton.icon(
                onPressed: _startEmpty,
                icon: const Icon(Icons.flash_on, size: 18),
                label: const Text('Пустая тренировка'),
              ),
              const Spacer(),
              FilterChip(
                label: const Text('Архив'),
                selected: _showArchived,
                onSelected: (v) => setState(() => _showArchived = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: plansAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Ошибка: $e')),
            data: (plans) {
              final visible = _showArchived
                  ? plans
                  : plans.where((p) => !p.plan.isArchived).toList();
              if (visible.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Планы пока не созданы.\nСоздайте план, чтобы назначать его в расписание и запускать в один клик.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) => _buildPlanCard(visible[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPlanCard(PlanWithDetails d) {
    final theme = Theme.of(context);
    final scheduleSummary = d.schedules.isEmpty
        ? 'Без расписания'
        : d.schedules.map((s) {
            final t = ScheduleType.fromDb(s.scheduleType);
            return t == ScheduleType.oneOff
                ? (s.scheduledDate != null
                    ? formatShortDate(s.scheduledDate!)
                    : '')
                : formatWeekdayMask(s.weekdayMask ?? 0);
          }).where((x) => x.isNotEmpty).join(' · ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    d.plan.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: d.plan.isArchived
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    final repo = ref.read(workoutRepositoryProvider);
                    switch (v) {
                      case 'edit':
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PlanEditorScreen(existing: d),
                          ),
                        );
                      case 'schedule':
                        await showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => ScheduleSheet(planDetails: d),
                        );
                      case 'duplicate':
                        await repo.duplicatePlan(d.plan.id);
                      case 'archive':
                        await repo.setPlanArchived(
                          d.plan.id,
                          !d.plan.isArchived,
                        );
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Редактировать'),
                    ),
                    const PopupMenuItem(
                      value: 'schedule',
                      child: Text('Расписание'),
                    ),
                    const PopupMenuItem(
                      value: 'duplicate',
                      child: Text('Дублировать'),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(
                        d.plan.isArchived ? 'Восстановить' : 'В архив',
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              '${d.muscleGroup.name} · ${d.items.length} упр. · $scheduleSummary',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilledButton.icon(
                  onPressed:
                      d.plan.isArchived ? null : () => _startPlan(d.plan.id),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('Начать'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ScheduleSheet(planDetails: d),
                    );
                  },
                  icon: const Icon(Icons.event_repeat, size: 18),
                  label: const Text('График'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
