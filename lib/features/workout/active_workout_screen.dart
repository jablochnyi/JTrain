import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/workout_repository.dart';
import '../plans/exercises_screen.dart';

class ActiveWorkoutScreen extends ConsumerStatefulWidget {
  const ActiveWorkoutScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  ConsumerState<ActiveWorkoutScreen> createState() =>
      _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends ConsumerState<ActiveWorkoutScreen> {
  Timer? _clockTimer;
  bool _forgottenPromptShown = false;
  final Set<String> _expandedIds = {};
  bool _initializedExpansion = false;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _maybeShowForgottenDialog(
    WorkoutSession session,
    int thresholdHours,
  ) async {
    if (_forgottenPromptShown) return;
    if (SessionStatus.fromDb(session.status) != SessionStatus.inProgress) {
      return;
    }
    final elapsedMs = nowUtcMs() - session.startedAtUtc;
    if (elapsedMs < thresholdHours * 3600 * 1000) return;

    _forgottenPromptShown = true;
    final elapsedHours = (elapsedMs / 3600000).toStringAsFixed(1);
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Незавершённая тренировка'),
        content: Text(
          'Эта сессия идёт уже $elapsedHours ч (порог: $thresholdHours ч). '
          'Как вы хотите поступить?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Отменить сессию'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'manual'),
            child: const Text('Указать время'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'now'),
            child: const Text('Завершить сейчас'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    final repo = ref.read(workoutRepositoryProvider);
    switch (action) {
      case 'now':
        await repo.completeSession(sessionId: session.id);
        if (mounted) Navigator.pop(context);
      case 'cancel':
        await repo.cancelSession(session.id);
        if (mounted) Navigator.pop(context);
      case 'manual':
        await _pickEndedAtAndComplete(session);
    }
  }

  Future<void> _pickEndedAtAndComplete(WorkoutSession session) async {
    final startLocal =
        DateTime.fromMillisecondsSinceEpoch(session.startedAtUtc, isUtc: true)
            .toLocal();
    final initial = DateTime.now().isBefore(startLocal)
        ? startLocal
        : startLocal.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(startLocal.year, startLocal.month, startLocal.day),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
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
    await ref.read(workoutRepositoryProvider).completeSession(
          sessionId: session.id,
          endedAtUtc: endedUtc,
        );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _finishDialog(SessionWithDetails details) async {
    var saveToPlan = false;
    final notesCtrl = TextEditingController(text: details.session.notes);
    final hasPlan = details.session.sourcePlanId != null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Завершить тренировку?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration:
                    const InputDecoration(labelText: 'Заметка (необязательно)'),
              ),
              if (hasPlan) ...[
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: saveToPlan,
                  onChanged: (v) => setLocal(() => saveToPlan = v ?? false),
                  title: const Text(
                    'Сохранить изменения в исходный план',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Продолжить'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Завершить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(workoutRepositoryProvider).completeSession(
          sessionId: details.session.id,
          notes: notesCtrl.text.trim(),
          saveChangesToPlan: saveToPlan,
        );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _addExercise() async {
    final picked = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(
        builder: (_) => const ExercisesScreen(selectionMode: true),
      ),
    );
    if (picked == null) return;
    await ref
        .read(workoutRepositoryProvider)
        .addExerciseToSession(widget.sessionId, picked);
  }

  Future<void> _confirmRemoveExercise(SessionExerciseWithSets ex) async {
    if (ex.sets.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Удалить упражнение?'),
          content: Text(
            'У «${ex.exercise.exerciseNameSnapshot}» уже есть ${ex.sets.length} подх. '
            'Удалить из текущей тренировки?',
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
      if (ok != true) return;
    }
    await ref
        .read(workoutRepositoryProvider)
        .removeExerciseFromSession(ex.exercise.id);
  }

  @override
  Widget build(BuildContext context) {
    final detailsAsync = ref.watch(sessionDetailsProvider(widget.sessionId));
    final domainSettings = ref.watch(domainSettingsProvider).value;
    final thresholdHours = domainSettings?.forgottenSessionThresholdHours ?? 12;

    return detailsAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Тренировка')),
        body: Center(child: Text('Ошибка: $e')),
      ),
      data: (details) {
        if (details == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Тренировка')),
            body: const Center(child: Text('Сессия не найдена')),
          );
        }

        if (!_initializedExpansion && details.exercises.isNotEmpty) {
          _initializedExpansion = true;
          _expandedIds.add(details.exercises.first.exercise.id);
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _maybeShowForgottenDialog(details.session, thresholdHours);
          }
        });

        final elapsedSec = (nowUtcMs() - details.session.startedAtUtc) ~/ 1000;
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  details.session.planNameSnapshot,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16),
                ),
                Text(
                  'Длительность: ${formatDurationClock(elapsedSec)} · '
                  'старт ${formatTimeFromUtcMs(details.session.startedAtUtc)}',
                  style: tnum(
                    TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'manual_end') {
                    await _pickEndedAtAndComplete(details.session);
                  } else if (v == 'cancel') {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Отменить тренировку?'),
                        content: const Text(
                          'Сессия будет помечена как отменённая и не попадёт в статистику.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Нет'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Отменить'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true && mounted) {
                      final nav = Navigator.of(this.context);
                      await ref
                          .read(workoutRepositoryProvider)
                          .cancelSession(details.session.id);
                      if (mounted) nav.pop();
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'manual_end',
                    child: Text('Указать время окончания'),
                  ),
                  PopupMenuItem(
                    value: 'cancel',
                    child: Text('Отменить тренировку'),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              if (details.exercises.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    border: Border.all(color: theme.colorScheme.outline),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Добавьте упражнения, чтобы начать записывать подходы.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final ex in details.exercises) ...[
                  _ExerciseAccordionCard(
                    sessionId: widget.sessionId,
                    data: ex,
                    expanded: _expandedIds.contains(ex.exercise.id),
                    onToggle: () {
                      setState(() {
                        if (!_expandedIds.remove(ex.exercise.id)) {
                          _expandedIds.add(ex.exercise.id);
                        }
                      });
                    },
                    onRemove: () => _confirmRemoveExercise(ex),
                  ),
                  const SizedBox(height: 10),
                ],
              OutlinedButton.icon(
                onPressed: _addExercise,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить упражнение'),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outline),
                ),
              ),
              child: FilledButton(
                onPressed: () => _finishDialog(details),
                child: const Text('Завершить тренировку'),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ExerciseAccordionCard extends ConsumerWidget {
  const _ExerciseAccordionCard({
    required this.sessionId,
    required this.data,
    required this.expanded,
    required this.onToggle,
    required this.onRemove,
  });

  final String sessionId;
  final SessionExerciseWithSets data;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = data.exercise;
    final tracking = TrackingType.fromDb(ex.trackingTypeSnapshot);
    final doneCount = data.sets.where((s) => s.isCompleted).length;
    final theme = Theme.of(context);
    final prevResult = ex.exerciseId == null
        ? null
        : ref
            .watch(
              previousExerciseResultProvider((
                exerciseId: ex.exerciseId!,
                excludeSessionId: sessionId,
              )),
            )
            .value;

    final subtitleParts = [
      '$doneCount/${data.sets.length} подх.',
      ex.muscleGroupSnapshot,
    ];

    return Card(
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ex.exerciseNameSnapshot,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitleParts.join(' · '),
                          style: tnum(
                            TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (prevResult != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Прошлая (${formatShortDate(prevResult.localDate)}): '
                            '${prevResult.compactText}',
                            style: tnum(
                              TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: onRemove,
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                children: [
                  _buildHeaderRow(tracking, theme),
                  const SizedBox(height: 4),
                  for (final s in data.sets)
                    _SetRow(
                      key: ValueKey(s.id),
                      setEntry: s,
                      tracking: tracking,
                      sessionExerciseId: ex.id,
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await ref
                                .read(workoutRepositoryProvider)
                                .addSetEntry(ex.id);
                          },
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Подход'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderRow(TrackingType tracking, ThemeData theme) {
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Row(
      children: [
        SizedBox(width: 28, child: Text('#', style: style)),
        if (tracking == TrackingType.weightReps) ...[
          Expanded(child: Text('Вес (кг)', style: style)),
          const SizedBox(width: 8),
          Expanded(child: Text('Повт.', style: style)),
        ] else if (tracking == TrackingType.bodyweightReps) ...[
          Expanded(child: Text('Повторения', style: style)),
        ] else ...[
          Expanded(child: Text('Секунды', style: style)),
        ],
        const SizedBox(width: 44),
        const SizedBox(width: 30),
      ],
    );
  }
}

class _SetRow extends ConsumerStatefulWidget {
  const _SetRow({
    super.key,
    required this.setEntry,
    required this.tracking,
    required this.sessionExerciseId,
  });

  final SetEntry setEntry;
  final TrackingType tracking;
  final String sessionExerciseId;

  @override
  ConsumerState<_SetRow> createState() => _SetRowState();
}

class _SetRowState extends ConsumerState<_SetRow> {
  late final TextEditingController _weightCtrl;
  late final TextEditingController _repsCtrl;
  late final TextEditingController _durCtrl;

  @override
  void initState() {
    super.initState();
    _weightCtrl = TextEditingController(
      text: widget.setEntry.weightKg == null
          ? ''
          : (widget.setEntry.weightKg! ==
                  widget.setEntry.weightKg!.roundToDouble()
              ? widget.setEntry.weightKg!.toInt().toString()
              : widget.setEntry.weightKg!.toStringAsFixed(1)),
    );
    _repsCtrl = TextEditingController(
      text: widget.setEntry.reps?.toString() ?? '',
    );
    _durCtrl = TextEditingController(
      text: widget.setEntry.durationSec?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _repsCtrl.dispose();
    _durCtrl.dispose();
    super.dispose();
  }

  double? _parseDouble(String v) =>
      double.tryParse(v.trim().replaceAll(',', '.'));

  int? _parseInt(String v) => int.tryParse(v.trim());

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(workoutRepositoryProvider);
    final s = widget.setEntry;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${s.setNumber}',
              style: tnum(const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          if (widget.tracking == TrackingType.weightReps) ...[
            Expanded(
              child: TextField(
                controller: _weightCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: tnum(const TextStyle(fontSize: 14)),
                decoration: const InputDecoration(hintText: '0'),
                onChanged: (v) {
                  repo.updateSetEntry(
                    setId: s.id,
                    weightKg: _parseDouble(v),
                    updateWeight: true,
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _repsCtrl,
                keyboardType: TextInputType.number,
                style: tnum(const TextStyle(fontSize: 14)),
                decoration: const InputDecoration(hintText: '0'),
                onChanged: (v) {
                  repo.updateSetEntry(
                    setId: s.id,
                    reps: _parseInt(v),
                    updateReps: true,
                  );
                },
              ),
            ),
          ] else if (widget.tracking == TrackingType.bodyweightReps) ...[
            Expanded(
              child: TextField(
                controller: _repsCtrl,
                keyboardType: TextInputType.number,
                style: tnum(const TextStyle(fontSize: 14)),
                decoration: const InputDecoration(hintText: '0'),
                onChanged: (v) {
                  repo.updateSetEntry(
                    setId: s.id,
                    reps: _parseInt(v),
                    updateReps: true,
                  );
                },
              ),
            ),
          ] else ...[
            Expanded(
              child: TextField(
                controller: _durCtrl,
                keyboardType: TextInputType.number,
                style: tnum(const TextStyle(fontSize: 14)),
                decoration: const InputDecoration(hintText: '0'),
                onChanged: (v) {
                  repo.updateSetEntry(
                    setId: s.id,
                    durationSec: _parseInt(v),
                    updateDuration: true,
                  );
                },
              ),
            ),
          ],
          SizedBox(
            width: 44,
            child: Checkbox(
              value: s.isCompleted,
              onChanged: (v) {
                repo.updateSetEntry(
                  setId: s.id,
                  isCompleted: v ?? false,
                );
              },
            ),
          ),
          SizedBox(
            width: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 16,
              icon: const Icon(Icons.close),
              onPressed: () {
                repo.deleteSetEntry(s.id, widget.sessionExerciseId);
              },
            ),
          ),
        ],
      ),
    );
  }
}
